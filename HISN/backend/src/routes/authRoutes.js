const express = require("express");
const router = express.Router();

const { authenticateToken } = require("../middleware/authMiddleware");
const { authorizeRoles } = require("../middleware/roleMiddleware");

const {
  registerDoctor,
  loginUser,
  verifyEmail,
  requestPasswordReset,
  resetPassword,
} = require("../controllers/authController");

// Doctor Registration
router.post("/register", registerDoctor);

// User Login
router.post("/login", loginUser);

// Email Verification
router.post("/verify-email", verifyEmail);
router.get("/verify-email", verifyEmail);

// Forgot Password
router.post("/forgot-password", requestPasswordReset);
// Reset Password
router.post("/reset-password", resetPassword);
// Get Current Authenticated User
router.get("/me", authenticateToken, (req, res) => {
  res.status(200).json({
    status: "SUCCESS",
    message: "Authenticated user retrieved successfully.",
    user: req.user,
  });
});

// Security Officer Protected Route
router.get(
  "/security-test",
  authenticateToken,
  authorizeRoles("security_officer", "admin"),
  (req, res) => {
    res.status(200).json({
      status: "SUCCESS",
      message: "Security access granted.",
      user: req.user,
    });
  },
);

module.exports = router;
