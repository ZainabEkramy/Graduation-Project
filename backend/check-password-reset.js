const pool = require("./src/config/db");

async function checkIndexes() {
  try {
    const result = await pool.query(
      "SELECT indexname FROM pg_indexes WHERE tablename = $1 ORDER BY indexname",
      ["password_reset_tokens"]
    );

    console.log("PASSWORD RESET INDEXES:");
    console.table(result.rows);
  } catch (error) {
    console.error("DATABASE ERROR:", error.message);
  } finally {
    await pool.end();
  }
}

checkIndexes();