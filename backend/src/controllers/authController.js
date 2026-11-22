const pool = require("../config/db");
const bcrypt = require("bcryptjs");
const crypto = require("crypto");
const jwt = require("jsonwebtoken");

const {
  sendVerificationEmail,
  sendPasswordResetEmail,
} = require("../services/emailService");

// ==========================================
// Email Verification Token Generator
// ==========================================

const createEmailVerificationToken = async (client, userId) => {
  const token = crypto.randomBytes(32).toString("hex");

  const tokenHash = crypto.createHash("sha256").update(token).digest("hex");

  const expiresAt = new Date(Date.now() + 30 * 60 * 1000);

  await client.query(
    `INSERT INTO email_verification_tokens
     (user_id, token_hash, expires_at)
     VALUES ($1, $2, $3)`,
    [userId, tokenHash, expiresAt],
  );

  return token;
};

// ==========================================
// Doctor Registration
// ==========================================

const registerDoctor = async (req, res) => {
  const { full_name, email, phone, specialty, password } = req.body;

  if (!full_name || !email || !phone || !specialty || !password) {
    return res.status(400).json({
      status: "ERROR",
      message: "Full name, email, phone, specialty, and password are required.",
    });
  }

  if (
    typeof full_name !== "string" ||
    typeof email !== "string" ||
    typeof phone !== "string" ||
    typeof specialty !== "string" ||
    typeof password !== "string"
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Invalid input data.",
    });
  }

  const normalizedName = full_name.trim();
  const normalizedEmail = email.trim().toLowerCase();
  const normalizedPhone = phone.trim();
  const normalizedSpecialty = specialty.trim();

  if (!normalizedName || normalizedName.length > 150) {
    return res.status(400).json({
      status: "ERROR",
      message: "Full name must be between 1 and 150 characters.",
    });
  }

  if (
    normalizedEmail.length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail)
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Please provide a valid email address.",
    });
  }

  if (
    normalizedPhone.length > 20 ||
    !/^[+]?[\d\s()-]{8,20}$/.test(normalizedPhone)
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Please provide a valid phone number.",
    });
  }

  if (!normalizedSpecialty || normalizedSpecialty.length > 100) {
    return res.status(400).json({
      status: "ERROR",
      message: "Specialty must be between 1 and 100 characters.",
    });
  }

  if (password.length < 8 || password.length > 72) {
    return res.status(400).json({
      status: "ERROR",
      message: "Password must be between 8 and 72 characters.",
    });
  }

  if (!process.env.FRONTEND_URL) {
    console.error("FRONTEND_URL is not configured.");

    return res.status(500).json({
      status: "ERROR",
      message: "Email verification is not configured.",
    });
  }

  let client;
  let transactionStarted = false;
  let verificationToken;

  try {
    client = await pool.connect();

    await client.query("BEGIN");
    transactionStarted = true;

    const existingUser = await client.query(
      "SELECT id FROM users WHERE email = $1",
      [normalizedEmail],
    );

    if (existingUser.rows.length > 0) {
      await client.query("ROLLBACK");
      transactionStarted = false;

      return res.status(409).json({
        status: "ERROR",
        message: "An account with this email already exists.",
      });
    }

    const passwordHash = await bcrypt.hash(password, 12);

    const userResult = await client.query(
      `INSERT INTO users (full_name, email, password_hash)
       VALUES ($1, $2, $3)
       RETURNING id, full_name, email, is_active, email_verified, created_at`,
      [normalizedName, normalizedEmail, passwordHash],
    );

    const user = userResult.rows[0];

    const roleResult = await client.query(
      "SELECT id FROM roles WHERE name = $1",
      ["doctor"],
    );

    if (roleResult.rows.length === 0) {
      throw new Error("Doctor role is not configured.");
    }

    await client.query(
      `INSERT INTO user_roles (user_id, role_id)
       VALUES ($1, $2)`,
      [user.id, roleResult.rows[0].id],
    );

    await client.query(
      `INSERT INTO doctor_profiles (user_id, phone, specialty)
       VALUES ($1, $2, $3)`,
      [user.id, normalizedPhone, normalizedSpecialty],
    );

    verificationToken = await createEmailVerificationToken(client, user.id);

    await client.query("COMMIT");
    transactionStarted = false;

    client.release();
    client = null;

    const backendUrl = `http://localhost:${process.env.PORT || 5000}`;
    const verificationUrl = `${backendUrl}/api/auth/verify-email?token=${encodeURIComponent(
      verificationToken,
    )}`;

    try {
      await sendVerificationEmail({
        to: normalizedEmail,
        verificationUrl,
      });
    } catch (emailError) {
      console.error("Verification email sending failed:", emailError.message);

      return res.status(503).json({
        status: "ERROR",
        accountCreated: true,
        message:
          "Your account was created, but the verification email could not be sent. Please contact support for assistance.",
      });
    }

    return res.status(201).json({
      status: "SUCCESS",
      message:
        "Doctor account created successfully. A verification email has been sent to your email address.",
      user,
    });
  } catch (error) {
    if (transactionStarted && client) {
      try {
        await client.query("ROLLBACK");
      } catch (rollbackError) {
        console.error("Registration rollback failed:", rollbackError.message);
      }
    }

    if (error.code === "23505") {
      return res.status(409).json({
        status: "ERROR",
        message: "An account with this email already exists.",
      });
    }

    console.error("Doctor registration failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to create doctor account.",
    });
  } finally {
    if (client) {
      client.release();
    }
  }
};

// ==========================================
// User Login
// ==========================================

const loginUser = async (req, res) => {
  const { email, password } = req.body;

  if (
    typeof email !== "string" ||
    typeof password !== "string" ||
    !email.trim() ||
    !password
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Email and password are required.",
    });
  }

  const normalizedEmail = email.trim().toLowerCase();

  if (normalizedEmail.length > 254 || password.length > 72) {
    return res.status(400).json({
      status: "ERROR",
      message: "Invalid login credentials.",
    });
  }

  try {
    const result = await pool.query(
      `SELECT
         u.id,
         u.full_name,
         u.email,
         u.password_hash,
         u.is_active,
         u.email_verified,
         COALESCE(
           ARRAY_AGG(r.name) FILTER (WHERE r.name IS NOT NULL),
           ARRAY[]::varchar[]
         ) AS roles
       FROM users u
       LEFT JOIN user_roles ur ON ur.user_id = u.id
       LEFT JOIN roles r ON r.id = ur.role_id
       WHERE u.email = $1
       GROUP BY u.id`,
      [normalizedEmail],
    );

    if (result.rows.length === 0) {
      return res.status(401).json({
        status: "ERROR",
        message: "Invalid email or password.",
      });
    }

    const user = result.rows[0];

    const passwordMatches = await bcrypt.compare(password, user.password_hash);

    if (!passwordMatches) {
      return res.status(401).json({
        status: "ERROR",
        message: "Invalid email or password.",
      });
    }

    if (!user.is_active) {
      return res.status(403).json({
        status: "ERROR",
        message: "This account is inactive.",
      });
    }

    if (!user.email_verified) {
      return res.status(403).json({
        status: "ERROR",
        message: "Please verify your email before logging in.",
      });
    }

    if (user.roles.length === 0) {
      return res.status(403).json({
        status: "ERROR",
        message: "No role assigned to this account.",
      });
    }

    if (!process.env.JWT_SECRET) {
      throw new Error("JWT_SECRET is not configured.");
    }

    const accessToken = jwt.sign(
      {
        roles: user.roles,
      },
      process.env.JWT_SECRET,
      {
        subject: String(user.id),
        expiresIn: process.env.JWT_EXPIRES_IN || "15m",
      },
    );

    return res.status(200).json({
      status: "SUCCESS",
      message: "Login successful.",
      accessToken,
      tokenType: "Bearer",
      expiresIn: process.env.JWT_EXPIRES_IN || "15m",
      user: {
        id: user.id,
        full_name: user.full_name,
        email: user.email,
        roles: user.roles,
      },
    });
  } catch (error) {
    console.error("Login failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to process login.",
    });
  }
};

// ==========================================
// Email Verification
// ==========================================

const verifyEmail = async (req, res) => {
  const token = req.body?.token || req.query?.token;

  if (typeof token !== "string" || !token.trim()) {
    return res.status(400).json({
      status: "ERROR",
      message: "Verification token is required.",
    });
  }

  let client;
  let transactionStarted = false;

  try {
    const tokenHash = crypto
      .createHash("sha256")
      .update(token.trim())
      .digest("hex");

    client = await pool.connect();

    await client.query("BEGIN");
    transactionStarted = true;

    const tokenResult = await client.query(
      `SELECT id, user_id
       FROM email_verification_tokens
       WHERE token_hash = $1
         AND used_at IS NULL
         AND expires_at > NOW()
       FOR UPDATE`,
      [tokenHash],
    );

    if (tokenResult.rows.length === 0) {
      await client.query("ROLLBACK");
      transactionStarted = false;

      return res.status(400).json({
        status: "ERROR",
        message: "Invalid or expired verification token.",
      });
    }

    const verification = tokenResult.rows[0];

    await client.query(
      `UPDATE users
       SET email_verified = TRUE,
           updated_at = NOW()
       WHERE id = $1`,
      [verification.user_id],
    );

    await client.query(
      `UPDATE email_verification_tokens
       SET used_at = NOW()
       WHERE id = $1`,
      [verification.id],
    );

    await client.query("COMMIT");
    transactionStarted = false;

    if (req.method === "GET") {
      const frontendUrl = (
        process.env.FRONTEND_URL || "http://localhost:5173"
      ).replace(/\/+$/, "");
      return res.redirect(`${frontendUrl}/?verified=1`);
    }

    return res.status(200).json({
      status: "SUCCESS",
      message: "Email verified successfully. You can now log in.",
    });
  } catch (error) {
    if (transactionStarted && client) {
      try {
        await client.query("ROLLBACK");
      } catch (rollbackError) {
        console.error("Verification rollback failed:", rollbackError.message);
      }
    }

    console.error("Email verification failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to verify email.",
    });
  } finally {
    if (client) {
      client.release();
    }
  }
};

// ==========================================
// Forgot Password
// ==========================================

const requestPasswordReset = async (req, res) => {
  const { email } = req.body;

  if (
    typeof email !== "string" ||
    !email.trim() ||
    email.trim().length > 254 ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Please provide a valid email address.",
    });
  }

  const normalizedEmail = email.trim().toLowerCase();

  if (!process.env.FRONTEND_URL) {
    console.error("FRONTEND_URL is not configured.");

    return res.status(500).json({
      status: "ERROR",
      message: "Password reset is not configured.",
    });
  }

  let client;
  let resetTokenHash;

  const genericResponse = {
    status: "SUCCESS",
    message:
      "If an account exists with this email, a password reset link will be sent.",
  };

  try {
    client = await pool.connect();

    const userResult = await client.query(
      "SELECT id FROM users WHERE email = $1",
      [normalizedEmail],
    );

    if (userResult.rows.length === 0) {
      return res.status(200).json(genericResponse);
    }

    const userId = userResult.rows[0].id;

    const token = crypto.randomBytes(32).toString("hex");

    resetTokenHash = crypto.createHash("sha256").update(token).digest("hex");

    const expiresAt = new Date(Date.now() + 30 * 60 * 1000);

    // Save the token and invalidate previous tokens atomically.
    await client.query("BEGIN");

    await client.query(
      `UPDATE password_reset_tokens
       SET used_at = NOW()
       WHERE user_id = $1
         AND used_at IS NULL`,
      [userId],
    );

    await client.query(
      `INSERT INTO password_reset_tokens
       (user_id, token_hash, expires_at)
       VALUES ($1, $2, $3)`,
      [userId, resetTokenHash, expiresAt],
    );

    await client.query("COMMIT");

    const frontendUrl = process.env.FRONTEND_URL.replace(/\/+$/, "");

    const resetUrl = `${frontendUrl}/reset-password?token=${encodeURIComponent(
      token,
    )}`;

    try {
      await sendPasswordResetEmail({
        to: normalizedEmail,
        resetUrl,
      });
    } catch (emailError) {
      console.error("Password reset email sending failed:", emailError.message);

      // Invalidate the token if the email could not be sent.
      await client.query(
        `UPDATE password_reset_tokens
         SET used_at = NOW()
         WHERE token_hash = $1
           AND used_at IS NULL`,
        [resetTokenHash],
      );

      return res.status(200).json(genericResponse);
    }

    return res.status(200).json(genericResponse);
  } catch (error) {
    console.error("Password reset request failed:", error.message);

    if (client && resetTokenHash) {
      try {
        await client.query(
          `UPDATE password_reset_tokens
           SET used_at = NOW()
           WHERE token_hash = $1
             AND used_at IS NULL`,
          [resetTokenHash],
        );
      } catch (cleanupError) {
        console.error(
          "Password reset token cleanup failed:",
          cleanupError.message,
        );
      }
    }

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to process your password reset request.",
    });
  } finally {
    if (client) {
      client.release();
    }
  }
};
// ==========================================
// Reset Password
// ==========================================

const resetPassword = async (req, res) => {
  const { token, newPassword } = req.body;

  if (
    typeof token !== "string" ||
    !/^[a-f0-9]{64}$/i.test(token)
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Invalid or expired password reset link.",
    });
  }

  if (
    typeof newPassword !== "string" ||
    newPassword.length < 8 ||
    Buffer.byteLength(newPassword, "utf8") > 72
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Password must be at least 8 characters long.",
    });
  }

  const tokenHash = crypto
    .createHash("sha256")
    .update(token)
    .digest("hex");

  let client;
  let transactionStarted = false;

  try {
    client = await pool.connect();

    await client.query("BEGIN");
    transactionStarted = true;

    const tokenResult = await client.query(
      `SELECT id, user_id
       FROM password_reset_tokens
       WHERE token_hash = $1
         AND used_at IS NULL
         AND expires_at > NOW()
       FOR UPDATE`,
      [tokenHash],
    );

    if (tokenResult.rows.length === 0) {
      await client.query("ROLLBACK");
      transactionStarted = false;

      return res.status(400).json({
        status: "ERROR",
        message: "Invalid or expired password reset link.",
      });
    }

    const resetRecord = tokenResult.rows[0];

    const passwordHash = await bcrypt.hash(newPassword, 12);

    await client.query(
      `UPDATE users
       SET password_hash = $1,
           updated_at = NOW()
       WHERE id = $2`,
      [passwordHash, resetRecord.user_id],
    );

    // Mark the used token and invalidate all other reset tokens.
    await client.query(
      `UPDATE password_reset_tokens
       SET used_at = NOW()
       WHERE user_id = $1
         AND used_at IS NULL`,
      [resetRecord.user_id],
    );

    await client.query("COMMIT");
    transactionStarted = false;

    return res.status(200).json({
      status: "SUCCESS",
      message: "Your password has been reset successfully.",
    });
  } catch (error) {
    if (client && transactionStarted) {
      try {
        await client.query("ROLLBACK");
      } catch (rollbackError) {
        console.error("Password reset rollback failed:", rollbackError.message);
      }
    }

    console.error("Password reset failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to reset your password.",
    });
  } finally {
    if (client) {
      client.release();
    }
  }
};
// ==========================================
// Export Controllers
// ==========================================

module.exports = {
  registerDoctor,
  loginUser,
  verifyEmail,
  requestPasswordReset,
  resetPassword,
};