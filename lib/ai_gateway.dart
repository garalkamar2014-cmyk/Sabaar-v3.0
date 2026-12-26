import 'account.dart';
import 'ai_service.dart' show AiException;
import 'config.dart';
import 'models.dart';

/// Where the assistant's requests go. With your own Groq key they go straight to Groq (as before).
/// Otherwise they go through the Sabaar server, signed in with Google, so no key is needed on the phone.
class Gateway {
  static bool own(AppState s) => s.groqKey.trim().isNotEmpty;

  static bool ready(AppState s) => own(s) || (AppConfig.hosted && Account.i.signedIn);

  static Uri chat(AppState s) => own(s) ? Uri.parse('https://api.groq.com/openai/v1/chat/completions') : Uri.parse('${AppConfig.workerUrl}/ai/chat');

  static Uri stt(AppState s) => own(s) ? Uri.parse('https://api.groq.com/openai/v1/audio/transcriptions') : Uri.parse('${AppConfig.workerUrl}/ai/transcribe');

  /// the Groq key, or a Google ID token for the server
  static Future<String> token(AppState s) async {
    if (own(s)) return s.groqKey.trim();
    if (!AppConfig.hosted) throw AiException('Add your Groq key in Settings first.');
    if (!Account.i.signedIn) throw AiException('Sign in with Google in Settings to use the assistant.');
    final t = await Account.i.idToken();
    if (t == null) throw AiException('Please sign in with Google again.');
    return t;
  }

  static String tooMany(String body) => body.contains('daily_limit') ? 'You used today\'s assistant allowance. It comes back tomorrow.' : 'Too many requests. Wait a minute and try again.';
}
