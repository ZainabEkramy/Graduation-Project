const nodemailer = require("nodemailer");

const transporter = nodemailer.createTransport({
  host: process.env.SMTP_HOST,
  port: Number(process.env.SMTP_PORT || 587),
  secure: false,
  auth: {
    user: process.env.SMTP_USER,
    pass: process.env.SMTP_PASS,
  },
});

const sendVerificationEmail = async ({ to, verificationUrl }) => {
  if (!to || !verificationUrl) {
    throw new Error("Recipient email and verification URL are required.");
  }

  const fromName = process.env.SMTP_FROM_NAME || "HISN";
  const fromEmail = process.env.SMTP_FROM_EMAIL;

  if (!fromEmail) {
    throw new Error("SMTP_FROM_EMAIL is not configured.");
  }

  return transporter.sendMail({
    from: {
      name: fromName,
      address: fromEmail,
    },
    to,
    subject: "Verify your HISN account",
    text: `Welcome to HISN. Please verify your email address using this link: ${verificationUrl}`,
    html: `
      <div style="font-family: Arial, sans-serif; max-width: 600px; margin: auto; padding: 24px; color: #263238;">
        <h2 style="color: #315b50;">Welcome to HISN</h2>
        <p>Your doctor account has been created successfully.</p>
        <p>Please verify your email address by clicking the button below:</p>
        <p style="margin: 28px 0;">
          <a href="${verificationUrl}"
             style="background-color: #315b50; color: white; padding: 12px 24px; text-decoration: none; border-radius: 6px; display: inline-block;">
            Verify Email Address
          </a>
        </p>
        <p>If you did not create this account, you can ignore this email.</p>
        <p style="font-size: 13px; color: #777;">HISN – Smart Care, Secure Connections</p>
      </div>
    `,
  });
};

const sendPasswordResetEmail = async ({ to, resetUrl }) => {
  if (!to || !resetUrl) {
    throw new Error("Recipient email and reset URL are required.");
  }

  const fromName = process.env.SMTP_FROM_NAME || "HISN";
  const fromEmail = process.env.SMTP_FROM_EMAIL;

  if (!fromEmail) {
    throw new Error("SMTP_FROM_EMAIL is not configured.");
  }

  return transporter.sendMail({
    from: {
      name: fromName,
      address: fromEmail,
    },
    to,
    subject: "Reset your HISN password",
    text: `We received a request to reset your HISN password. Use this link to reset it: ${resetUrl}. This link expires in 30 minutes. If you did not request this, you can ignore this email.`,
    html: `
      <div style="font-family: Arial, sans-serif; max-width: 600px; margin: auto; padding: 24px; color: #263238;">
        <h2 style="color: #315b50;">Reset Your HISN Password</h2>
        <p>We received a request to reset the password associated with your HISN account.</p>
        <p>Click the button below to choose a new password:</p>
        <p style="margin: 28px 0;">
          <a href="${resetUrl}"
             style="background-color: #315b50; color: white; padding: 12px 24px; text-decoration: none; border-radius: 6px; display: inline-block;">
            Reset Password
          </a>
        </p>
        <p>This link expires in <strong>30 minutes</strong> and can only be used once.</p>
        <p>If you did not request a password reset, you can safely ignore this email.</p>
        <p style="font-size: 13px; color: #777;">HISN – Smart Care, Secure Connections</p>
      </div>
    `,
  });
};

module.exports = {
  sendVerificationEmail,
  sendPasswordResetEmail,
};
