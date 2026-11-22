const express = require("express");
const router = express.Router();

const { checkDatabase } = require("../controllers/healthController");

// Database Health Check
router.get("/db", checkDatabase);

module.exports = router;
