
const jwt = require("jsonwebtoken");

const authenticateToken = (req, res, next) => {
  const authHeader = req.headers.authorization;

  // Check if token exists
  if (!authHeader || !authHeader.startsWith("Bearer ")) {
    return res.status(401).json({
      status: "ERROR",
      message: "Access token is required.",
    });
  }

  const token = authHeader.split(" ")[1];

  // Verify JWT
  try {
    const decoded = jwt.verify(token, process.env.JWT_SECRET);

    req.user = {
      id: decoded.sub,
      roles: decoded.roles,
    };

    next();
  } catch (error) {
    return res.status(401).json({
      status: "ERROR",
      message: "Invalid or expired access token.",
    });
  }
};

module.exports = { authenticateToken };
