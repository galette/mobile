package eu.galette

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** A fragment activity: the system needs one to ask for a fingerprint. */
class MainActivity : FlutterFragmentActivity() {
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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "eu.galette/lock")
            .setMethodCallHandler { call, result ->
                if (call.method == "hideInRecents") {
                    hideInRecents(call.arguments as Boolean)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun hideInRecents(hide: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!hide)
        } else if (hide) {
            // also prevents screenshots, there is no other way
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }
}
