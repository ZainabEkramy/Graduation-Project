const pool = require("./src/config/db");

async function checkDatabase() {
  try {
    const result = await pool.query(`
      SELECT table_name, column_name, data_type
      FROM information_schema.columns
      WHERE table_schema = 'public'
      ORDER BY table_name, ordinal_position
    `);

    console.table(result.rows);
  } catch (error) {
    console.log("Database error:", error.message);
  } finally {
    await pool.end();
  }
}

checkDatabase();
