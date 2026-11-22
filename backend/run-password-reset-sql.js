const fs = require("fs");
const pool = require("./src/config/db");

async function createTable() {
  try {
    const sql = fs.readFileSync("./create-password-reset-table.sql", "utf8");
    await pool.query(sql);
    console.log("SUCCESS: Password reset table created successfully.");
  } catch (error) {
    console.error("DATABASE ERROR:", error.message);
  } finally {
    await pool.end();
  }
}

createTable();
