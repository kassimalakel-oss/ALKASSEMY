// supabase/functions/send-verification-email/index.ts
import { serve } from 'https://deno.land/std@0.168.0/http/server.ts';

const RESEND_API_KEY = Deno.env.get('RESEND_API_KEY');
const FROM_EMAIL = Deno.env.get('FROM_EMAIL') || 'noreply@yourdomain.com';

serve(async (req) => {
  try {
    const { email, otp_code, name } = await req.json();

    if (!email || !otp_code) {
      return new Response(
        JSON.stringify({ error: 'Email and OTP code are required' }),
        { status: 400, headers: { 'Content-Type': 'application/json' } }
      );
    }

    // إرسال البريد باستخدام Resend API
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${RESEND_API_KEY}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        from: FROM_EMAIL,
        to: email,
        subject: 'رمز التحقق - ALQASEMYSOFT',
        html: `
          <!DOCTYPE html>
          <html dir="rtl">
          <head>
            <meta charset="UTF-8">
            <style>
              body { font-family: 'Cairo', Arial, sans-serif; line-height: 1.6; }
              .container { max-width: 500px; margin: 0 auto; padding: 20px; }
              .code { 
                font-size: 32px; 
                font-weight: bold; 
                text-align: center;
                padding: 20px;
                background: #f0f0f0;
                border-radius: 10px;
                letter-spacing: 10px;
              }
              .footer { font-size: 12px; color: #666; margin-top: 30px; text-align: center; }
            </style>
          </head>
          <body>
            <div class="container">
              <h2>مرحباً ${name || 'عميلنا العزيز'}!</h2>
              <p>شكراً لتسجيلك في <strong>ALQASEMYSOFT</strong> - نظام المحاسبي المتكامل.</p>
              <p>للتأكد من صحة بريدك الإلكتروني، يرجى إدخال الرمز التالي:</p>
              <div class="code">${otp_code}</div>
              <p>هذا الرمز صالح لمدة <strong>10 دقائق</strong> فقط.</p>
              <p>إذا لم تطلب هذا الرمز، يرجى تجاهل هذه الرسالة.</p>
              <hr />
              <div class="footer">
                © 2024 ALQASEMYSOFT - جميع الحقوق محفوظة
              </div>
            </div>
          </body>
          </html>
        `,
      }),
    });

    const data = await res.json();

    if (!res.ok) {
      throw new Error(data.message || 'Failed to send email');
    }

    return new Response(
      JSON.stringify({ success: true, message: 'Verification code sent' }),
      { status: 200, headers: { 'Content-Type': 'application/json' } }
    );
  } catch (error) {
    return new Response(
      JSON.stringify({ error: error.message }),
      { status: 500, headers: { 'Content-Type': 'application/json' } }
    );
  }
});