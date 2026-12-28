# Sign-in setup (Supabase and Google dashboards)

The app now asks for a code from the email, so two templates must show it.

Authentication > Emails > Templates

**Confirm signup**, subject `Your Pixel Mall code`

    <p>Your Pixel Mall code is <strong>{{ .Token }}</strong></p>
    <p>It expires soon. If you did not sign up, ignore this email.</p>

**Reset password**, subject `Reset your Pixel Mall password`

    <p>Your password reset code is <strong>{{ .Token }}</strong></p>
    <p>If you did not ask for this, ignore this email.</p>

Authentication > Emails > SMTP Settings

Turn on custom SMTP (Resend: host `smtp.resend.com`, port `465`, user
`resend`, password = your API key). The sender must be on a domain you have
verified in Resend. Without this, Supabase only emails your own team.

Google

    cd android
    .\gradlew signingReport

Copy the SHA-1. In Google Cloud Console > Credentials, the project that owns
client 868113620560 needs an **Android** OAuth client with package
`com.pixelmall.app` and that SHA-1.
