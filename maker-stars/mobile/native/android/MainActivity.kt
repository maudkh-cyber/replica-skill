package com.makerstars.maker_stars

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var videoChannel: PrivateVideoChannel? = null
    private var videoPicker: PrivateVideoPicker? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        videoChannel?.close()
        videoChannel = PrivateVideoChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        videoPicker?.close()
        videoPicker = PrivateVideoPicker(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == PrivateVideoPicker.REQUEST) videoPicker?.onResult(resultCode, data)
    }

    override fun onStop() {
        videoChannel?.cancelActive()
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        videoChannel?.close()
        videoChannel = null
        videoPicker?.close()
        videoPicker = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
