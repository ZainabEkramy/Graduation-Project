const pool = require("./src/config/db");

async function checkConstraints() {
  try {
    const result = await pool.query(`
      SELECT
        tc.table_name,
        tc.constraint_name,
        tc.constraint_type,
        kcu.column_name,
        ccu.table_name AS foreign_table,
        ccu.column_name AS foreign_column
      FROM information_schema.table_constraints tc
      LEFT JOIN information_schema.key_column_usage kcu
        ON tc.constraint_name = kcu.constraint_name
        AND tc.table_schema = kcu.table_schema
      LEFT JOIN information_schema.constraint_column_usage ccu
        ON tc.constraint_name = ccu.constraint_name
        AND tc.table_schema = ccu.table_schema
      WHERE tc.table_schema = 'public'
        AND tc.table_name IN ('users', 'email_verification_tokens')
      ORDER BY tc.table_name, tc.constraint_type;
    `);

    console.table(result.rows);
  } catch (error) {
    console.log("Database error:", error.message);
  } finally {
    await pool.end();
  }
}

checkConstraints();
