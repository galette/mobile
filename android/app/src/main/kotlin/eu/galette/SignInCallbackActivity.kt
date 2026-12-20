package eu.galette

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import com.linusu.flutter_web_auth_2.CallbackActivity
import com.linusu.flutter_web_auth_2.FlutterWebAuth2Plugin

/**
 * Where the browser comes back to once signed in.
 *
 * The plugin only remembers in memory that it waits for an answer. When the
 * system closed the application meanwhile, the plugin would lose the answer and
 * leave a blank page: give it to the main activity instead.
 */
class SignInCallbackActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val answer = intent?.data
        if (answer != null && FlutterWebAuth2Plugin.callbacks.containsKey(answer.scheme)) {
            startActivity(Intent(this, CallbackActivity::class.java).setData(answer))
        } else {
            // not as data: Flutter would take it for the address of a screen
            startActivity(
                Intent(this, MainActivity::class.java)
                    .putExtra(MainActivity.EXTRA_LATE_ANSWER, answer?.toString())
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            )
        }
        finish()
    }
}
