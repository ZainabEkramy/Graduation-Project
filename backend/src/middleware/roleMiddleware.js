const authorizeRoles = (...allowedRoles) => {
  return (req, res, next) => {
    // Check authenticated user
    if (!req.user || !Array.isArray(req.user.roles)) {
      return res.status(401).json({
        status: "ERROR",
        message: "Authentication required.",
      });
    }

    // Check user permissions
    const hasPermission = req.user.roles.some((role) =>
      allowedRoles.includes(role),
    );

    if (!hasPermission) {
      return res.status(403).json({
        status: "ERROR",
        message: "You do not have permission to access this resource.",
      });
    }

    next();
  };
};

module.exports = { authorizeRoles };
