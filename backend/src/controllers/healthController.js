const pool = require("../config/db");

const checkDatabase = async (req, res) => {
  try {
    const result = await pool.query("SELECT NOW() AS current_time");

    res.status(200).json({
      status: "OK",
      message: "HISN Database is connected!",
      database: "PostgreSQL",
      time: result.rows[0].current_time,
    });
  } catch (error) {
    console.error("Database health check failed:", error.message);

    res.status(500).json({
      status: "ERROR",
      message: "Database connection failed!",
    });
  }
};

module.exports = { checkDatabase };
