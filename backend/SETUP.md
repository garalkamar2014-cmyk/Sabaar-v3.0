# Sabaar server setup (free, about 20 minutes, works from a phone browser)

You do this once. It gives you: the hosted assistant (no Groq key on the phone), Google sign-in, and live client pages.

## 1. Google Cloud (sign-in)
1. console.cloud.google.com → create a project "Sabaar".
2. APIs & Services → Library → enable **Google Drive API**.
3. OAuth consent screen → External → app name Sabaar, your email. Add scope `.../auth/drive.appdata`. Add yourself (and testers) under Test users. Later press "Publish app" (no review needed for this scope).
4. Credentials → Create credentials → OAuth client ID:
   - **Web application** → copy its Client ID. This is `googleWebClientId`.
   - **Android** → package name `com.sabaar.sabaar`, SHA-1 of your permanent key (see below).
5. SHA-1: on any computer with Java run
   `keytool -list -v -keystore sabaar-release-key.p12 -storetype PKCS12`
   and copy the SHA1 line. When you upload to Google Play with Play App Signing, also add Play's SHA-1 (Play Console → App integrity) as a second Android client.

## 2. Cloudflare (free)
1. Sign up at dash.cloudflare.com.
2. Storage & Databases → KV → Create namespace "SABAAR". Copy its ID.
3. Workers & Pages → Create → Worker → name `sabaar` → Deploy, then Edit code → paste all of `worker.js` → Deploy.
4. Worker → Settings → Bindings → Add → KV namespace → variable name `SABAAR` → pick the namespace.
5. Settings → Variables and Secrets:
   - Secret `GROQ_API_KEY` = your key from console.groq.com
   - Text `GOOGLE_CLIENT_ID` = the **Web** client ID from step 1
   - Text `DAILY_LIMIT` = `40` (assistant requests per user per day)
6. Copy the worker URL, like `https://sabaar.yourname.workers.dev`.

## 3. Put both values in the app
Edit `lib/config.dart` on GitHub:
- `workerUrl` = the worker URL (no slash at the end)
- `googleWebClientId` = the Web client ID

Commit. The build runs and the new APK has Account, Drive backup, the hosted assistant and live client pages.

## Notes
- Free limits: Cloudflare KV allows 1,000 writes a day, and every assistant call and every client-page update uses one. Fine for a few users. Upgrade Workers to the $5/month plan when you grow.
- Keep the Groq key only as the Cloudflare secret, never in the app.
- Keystore: GitHub → Settings → Secrets → `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD` (already used by the build).
