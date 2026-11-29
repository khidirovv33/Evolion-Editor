package com.evolion.spike.sp0_ffi_texture

import android.view.Surface
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry

/** JNI entry points of libevolion_sp0.so (see cpp/renderer.cpp). */
object NativeBridge {
    init {
        System.loadLibrary("evolion_sp0")
    }

    /** Hands the producer surface to the native render thread; null detaches it. */
    @JvmStatic
    external fun nativeSetSurface(surface: Surface?, width: Int, height: Int)
}

/**
 * SP-0 platform side: creates a Flutter SurfaceProducer and passes its Surface
 * to C++. Everything else (start/stop/stats) goes Dart -> C++ through FFI.
 */
class MainActivity : FlutterActivity() {
    private var producer: TextureRegistry.SurfaceProducer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "evolion/sp0")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "createTexture" -> {
                        val w = call.argument<Int>("width") ?: 1080
                        val h = call.argument<Int>("height") ?: 1920
                        result.success(createTexture(flutterEngine, w, h))
                    }
                    "releaseTexture" -> {
                        releaseTexture()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun createTexture(engine: FlutterEngine, width: Int, height: Int): Long {
        releaseTexture()
        val p = engine.renderer.createSurfaceProducer()
        p.setSize(width, height)
        p.setCallback(object : TextureRegistry.SurfaceProducer.Callback {
            // The engine may destroy and recreate the surface (e.g. app goes to
            // background with Impeller); re-attach the new one each time.
            override fun onSurfaceAvailable() {
                NativeBridge.nativeSetSurface(p.surface, p.width, p.height)
            }

            override fun onSurfaceCleanup() {
                NativeBridge.nativeSetSurface(null, 0, 0)
            }
        })
        NativeBridge.nativeSetSurface(p.surface, width, height)
        producer = p
        return p.id()
    }

    private fun releaseTexture() {
        producer?.let {
            NativeBridge.nativeSetSurface(null, 0, 0)
            it.release()
        }
        producer = null
    }

    override fun onDestroy() {
        releaseTexture()
        super.onDestroy()
    }
}
