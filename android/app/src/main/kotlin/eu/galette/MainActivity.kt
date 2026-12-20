package eu.galette

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        const val EXTRA_LATE_ANSWER = "lateAnswer"
    }

    /** Answer of the browser nothing was waiting for, see [SignInCallbackActivity]. */
    private var lateAnswer: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // otherwise, this intent has already been handled
        if (savedInstanceState == null) {
            lateAnswer = intent.getStringExtra(EXTRA_LATE_ANSWER)
        }
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(EXTRA_LATE_ANSWER)?.let { lateAnswer = it }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "eu.galette/sign_in")
            .setMethodCallHandler { call, result ->
                if (call.method == "takeLateAnswer") {
                    result.success(lateAnswer)
                    lateAnswer = null
                } else {
                    result.notImplemented()
                }
            }
    }
}
