const pool = require("../config/db");

// Get notifications for the authenticated user
const getNotifications = async (req, res) => {
  try {
    const result = await pool.query(
      `SELECT
         id,
         title,
         message,
         notification_type,
         is_read,
         created_at
       FROM notifications
       WHERE user_id = $1
       ORDER BY created_at DESC
       LIMIT 30`,
      [req.user.id],
    );

    const unreadResult = await pool.query(
      `SELECT COUNT(*) AS unread_count
       FROM notifications
       WHERE user_id = $1 AND is_read = FALSE`,
      [req.user.id],
    );

    return res.status(200).json({
      status: "SUCCESS",
      notifications: result.rows,
      unreadCount: Number(unreadResult.rows[0].unread_count),
    });
  } catch (error) {
    console.error("Get notifications failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to retrieve notifications.",
    });
  }
};

// Mark one notification as read
const markNotificationAsRead = async (req, res) => {
  try {
    const result = await pool.query(
      `UPDATE notifications
       SET is_read = TRUE
       WHERE id = $1 AND user_id = $2
       RETURNING id, is_read`,
      [req.params.id, req.user.id],
    );

    if (result.rows.length === 0) {
      return res.status(404).json({
        status: "ERROR",
        message: "Notification not found.",
      });
    }

    return res.status(200).json({
      status: "SUCCESS",
      message: "Notification marked as read.",
      notification: result.rows[0],
    });
  } catch (error) {
    console.error("Mark notification as read failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to update notification.",
    });
  }
};

// Mark all notifications as read
const markAllNotificationsAsRead = async (req, res) => {
  try {
    await pool.query(
      `UPDATE notifications
       SET is_read = TRUE
       WHERE user_id = $1 AND is_read = FALSE`,
      [req.user.id],
    );

    return res.status(200).json({
      status: "SUCCESS",
      message: "All notifications marked as read.",
    });
  } catch (error) {
    console.error("Mark all notifications as read failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to update notifications.",
    });
  }
};

module.exports = {
  getNotifications,
  markNotificationAsRead,
  markAllNotificationsAsRead,
};
