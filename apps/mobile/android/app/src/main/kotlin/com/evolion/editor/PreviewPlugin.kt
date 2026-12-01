package com.evolion.editor

import android.view.Surface
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/**
 * Live preview textures (ADR-0008). Dart asks for a texture for an open
 * project ("create"); the engine's preview thread renders into the
 * SurfaceProducer's Surface. Frames are driven from Dart through FFI
 * (evo_seek), so this channel is only used to create, resize and dispose.
 *
 * All calls run on the platform thread, as do the SurfaceProducer callbacks.
 */
class PreviewPlugin private constructor(private val textures: TextureRegistry) :
    MethodChannel.MethodCallHandler {

    private class Entry(val project: Long, val producer: TextureRegistry.SurfaceProducer) {
        var width = 0
        var height = 0
        var disposed = false
    }

    private val entries = HashMap<Long, Entry>()

    /** The entry whose surface each project (evo_project address) shows. */

    private val attached = HashMap<Long, Entry>()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "create" -> {
                    val project = call.longArg("project")
                    val width = call.intArg("width")
                    val height = call.intArg("height")
                    if (project == 0L || width <= 0 || height <= 0) {
                        result.error("invalid_argument", "project, width and height are required", null)
                        return
                    }
                    result.success(create(project, width, height))
                }
                "resize" -> {
                    val entry = entries[call.longArg("textureId")]
                    val width = call.intArg("width")
                    val height = call.intArg("height")
                    if (entry == null || width <= 0 || height <= 0) {
                        result.error("invalid_argument", "unknown texture or bad size", null)
                        return
                    }
                    resize(entry, width, height)
                    result.success(null)
                }
                "dispose" -> {
                    val detach = call.argument<Boolean>("detach") ?: true
                    entries.remove(call.longArg("textureId"))?.let { dispose(it, detach) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("preview_error", e.message, null)
        }
    }

    private fun create(project: Long, width: Int, height: Int): Long {
        val producer = textures.createSurfaceProducer()
        val entry = Entry(project, producer)
        entry.width = width
        entry.height = height
        producer.setSize(width, height)
        producer.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            // Flutter may destroy and recreate the surface (app in background,
            // renderer change): detach on cleanup, re-attach the new one.
            override fun onSurfaceAvailable() {
                if (!entry.disposed) attach(entry)
            }

            override fun onSurfaceCleanup() {
                if (!entry.disposed) detach(entry)
            }
        })
        attach(entry)
        entries[producer.id()] = entry
        return producer.id()
    }

    /** Same texture id: only the producer's buffer size changes. */
    private fun resize(entry: Entry, width: Int, height: Int) {
        entry.width = width
        entry.height = height
        entry.producer.setSize(width, height)
        // The producer may hand out a new Surface after setSize: re-attach.
        attach(entry)
    }

    private fun attach(entry: Entry) {
        attached[entry.project] = entry
        nativeSetSurface(entry.project, entry.producer.surface, entry.width, entry.height)
    }

    /** Detaches only if this entry's surface is the project's current one. */
    private fun detach(entry: Entry) {
        if (attached[entry.project] !== entry) return
        attached.remove(entry.project)
        nativeSetSurface(entry.project, null, 0, 0)
    }

    private fun dispose(entry: Entry, detach: Boolean = true) {
        entry.disposed = true
        // Detach first: the engine stops touching the surface before it is released.
        // Not after the project was closed: its preview is already gone and the
        // address may belong to a newer project.
        if (detach) {
            detach(entry)
        } else if (attached[entry.project] === entry) {
            attached.remove(entry.project)
        }
        entry.producer.release()
    }

    private fun disposeAll() {
        entries.values.forEach { dispose(it) }
        entries.clear()
    }

    companion object {
        init {
            System.loadLibrary("evolion_engine")
        }

        /**
         * evo_preview_set_surface for the evo_project* at [project] (ignored by
         * the engine once that project is closed). Null [surface] detaches.
         */
        @JvmStatic
        external fun nativeSetSurface(project: Long, surface: Surface?, width: Int, height: Int)

        private var channel: MethodChannel? = null
        private var plugin: PreviewPlugin? = null

        fun register(engine: FlutterEngine) {
            unregister()
            val p = PreviewPlugin(engine.renderer)
            val c = MethodChannel(engine.dartExecutor.binaryMessenger, "evolion/preview")
            c.setMethodCallHandler(p)
            plugin = p
            channel = c
        }

        fun unregister() {
            channel?.setMethodCallHandler(null)
            plugin?.disposeAll()
            channel = null
            plugin = null
        }

        private fun MethodCall.longArg(name: String): Long =
            (argument<Any>(name) as? Number)?.toLong() ?: 0L

        private fun MethodCall.intArg(name: String): Int =
            (argument<Any>(name) as? Number)?.toInt() ?: 0
    }
}
