package com.makerstars.maker_stars

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var videoChannel: PrivateVideoChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        videoChannel?.close()
        videoChannel = PrivateVideoChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onStop() {
        videoChannel?.cancelActive()
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        videoChannel?.close()
        videoChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
