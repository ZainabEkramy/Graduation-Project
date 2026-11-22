const pool = require("../config/db");

// Validate date format and actual calendar date
const isValidDate = (value) => {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value || "")) {
    return false;
  }

  const date = new Date(`${value}T00:00:00Z`);

  return (
    !Number.isNaN(date.getTime()) && date.toISOString().slice(0, 10) === value
  );
};

// Get active patients associated with the authenticated doctor
const getAllPatients = async (req, res) => {
  try {
    const result = await pool.query(
      `
      SELECT DISTINCT ON (p.id)
        p.id,
        p.patient_code,
        p.full_name,
        p.date_of_birth,
        p.gender,
        p.phone_number,
        p.emergency_contact_phone,
        p.blood_type,
        p.allergies,
        p.medical_history,
        p.initial_case_description,
        p.created_at,
        mv.id AS visit_id,
        mv.visit_date,
        mv.status
      FROM patients p
      INNER JOIN medical_visits mv
        ON mv.patient_id = p.id
      WHERE mv.doctor_id = $1
        AND mv.status = 'active'
      ORDER BY p.id, mv.visit_date DESC
      `,
      [req.user.id],
    );

    return res.status(200).json({
      status: "SUCCESS",
      count: result.rows.length,
      patients: result.rows,
    });
  } catch (error) {
    console.error("Get all patients failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to retrieve patients.",
    });
  }
};

// Create a new patient and link the patient to the authenticated doctor
const createPatient = async (req, res) => {
  const {
    full_name,
    date_of_birth,
    gender,
    phone_number,
    emergency_contact_phone,
    blood_type,
    allergies,
    medical_history,
    initial_case_description,
  } = req.body;

  if (
    !full_name?.trim() ||
    !date_of_birth ||
    !gender?.trim() ||
    !phone_number?.trim()
  ) {
    return res.status(400).json({
      status: "ERROR",
      message:
        "Full name, date of birth, gender, and phone number are required.",
    });
  }

  if (
    !isValidDate(date_of_birth) ||
    date_of_birth > new Date().toISOString().slice(0, 10)
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Date of birth cannot be invalid or in the future.",
    });
  }

  const phonePattern = /^\+?[\d\s()-]{7,20}$/;

  if (
    !phonePattern.test(phone_number.trim()) ||
    (emergency_contact_phone?.trim() &&
      !phonePattern.test(emergency_contact_phone.trim()))
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Please provide a valid phone number.",
    });
  }

  let client;

  try {
    client = await pool.connect();
    await client.query("BEGIN");

    const sequenceResult = await client.query(
      "SELECT nextval('patients_patient_code_seq') AS code_number",
    );

    const patientCode = `HISN-${String(
      sequenceResult.rows[0].code_number,
    ).padStart(6, "0")}`;

    const patientResult = await client.query(
      `
      INSERT INTO patients (
        patient_code,
        full_name,
        date_of_birth,
        gender,
        phone_number,
        emergency_contact_phone,
        blood_type,
        allergies,
        medical_history,
        initial_case_description
      )
      VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
      RETURNING *
      `,
      [
        patientCode,
        full_name.trim(),
        date_of_birth,
        gender.trim(),
        phone_number.trim(),
        emergency_contact_phone?.trim() || null,
        blood_type?.trim() || null,
        allergies?.trim() || null,
        medical_history?.trim() || null,
        initial_case_description?.trim() || null,
      ],
    );

    const patient = patientResult.rows[0];

    const visitResult = await client.query(
      `
      INSERT INTO medical_visits (
        patient_id,
        doctor_id,
        status,
        notes,
        admission_date
      )
      VALUES ($1, $2, 'active', $3, CURRENT_DATE)
      RETURNING id, visit_date, admission_date, status
      `,
      [patient.id, req.user.id, initial_case_description?.trim() || null],
    );

    await client.query("COMMIT");

    return res.status(201).json({
      status: "SUCCESS",
      message: "Patient created successfully.",
      patient: {
        ...patient,
        visit: visitResult.rows[0],
      },
    });
  } catch (error) {
    if (client) {
      await client.query("ROLLBACK");
    }

    console.error("Create patient failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to create patient.",
    });
  } finally {
    if (client) {
      client.release();
    }
  }
};

// Get all medical visits for a patient
const getPatientVisits = async (req, res) => {
  const { patientId } = req.params;

  if (!/^\d+$/.test(patientId) || BigInt(patientId) <= 0n) {
    return res.status(400).json({
      status: "ERROR",
      message: "Invalid patient ID.",
    });
  }

  try {
    const result = await pool.query(
      `
      SELECT
        mv.id AS visit_id,
        'VISIT-' || LPAD(mv.id::TEXT, 6, '0') AS visit_code,
        mv.patient_id,
        mv.doctor_id,
        mv.visit_date,
        mv.admission_date,
        mv.department,
        mv.chief_complaints,
        mv.diagnosis,
        mv.treatment_plan,
        mv.prescribed_medications,
        mv.discharge_date,
        mv.current_medical_condition,
        mv.status,
        mv.notes,
        mv.recovered_at
      FROM medical_visits mv
      INNER JOIN patients p
        ON p.id = mv.patient_id
      WHERE mv.patient_id = $1
        AND mv.doctor_id = $2
      ORDER BY mv.admission_date DESC, mv.id DESC
      `,
      [patientId, req.user.id],
    );

    if (result.rows.length === 0) {
      const patientResult = await pool.query(
        `
        SELECT 1
        FROM patients p
        INNER JOIN medical_visits mv
          ON mv.patient_id = p.id
        WHERE p.id = $1
          AND mv.doctor_id = $2
        LIMIT 1
        `,
        [patientId, req.user.id],
      );

      if (patientResult.rows.length === 0) {
        return res.status(404).json({
          status: "ERROR",
          message: "Patient not found.",
        });
      }
    }

    return res.status(200).json({
      status: "SUCCESS",
      count: result.rows.length,
      visits: result.rows,
    });
  } catch (error) {
    console.error("Get patient visits failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to retrieve medical visits.",
    });
  }
};

// Add a new medical visit for an existing patient
const createMedicalVisit = async (req, res) => {
  const { patientId } = req.params;

  const {
    admission_date,
    department,
    chief_complaints,
    diagnosis,
    treatment_plan,
    prescribed_medications,
    discharge_date,
    current_medical_condition,
  } = req.body;

  if (!/^\d+$/.test(patientId) || BigInt(patientId) <= 0n) {
    return res.status(400).json({
      status: "ERROR",
      message: "Invalid patient ID.",
    });
  }

  if (!admission_date || !isValidDate(admission_date)) {
    return res.status(400).json({
      status: "ERROR",
      message: "A valid admission date is required.",
    });
  }

  if (
    discharge_date &&
    (!isValidDate(discharge_date) || discharge_date < admission_date)
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Discharge date must be valid and cannot precede admission.",
    });
  }

  try {
    const patientResult = await pool.query(
      `
      SELECT p.id
      FROM patients p
      INNER JOIN medical_visits mv
        ON mv.patient_id = p.id
      WHERE p.id = $1
        AND mv.doctor_id = $2
      LIMIT 1
      `,
      [patientId, req.user.id],
    );

    if (patientResult.rows.length === 0) {
      return res.status(404).json({
        status: "ERROR",
        message: "Patient not found.",
      });
    }

    const result = await pool.query(
      `
      INSERT INTO medical_visits (
        patient_id,
        doctor_id,
        admission_date,
        department,
        chief_complaints,
        diagnosis,
        treatment_plan,
        prescribed_medications,
        discharge_date,
        current_medical_condition,
        status
      )
      VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 'active')
      RETURNING
        id AS visit_id,
        'VISIT-' || LPAD(id::TEXT, 6, '0') AS visit_code,
        patient_id,
        doctor_id,
        visit_date,
        admission_date,
        department,
        chief_complaints,
        diagnosis,
        treatment_plan,
        prescribed_medications,
        discharge_date,
        current_medical_condition,
        status
      `,
      [
        patientId,
        req.user.id,
        admission_date,
        department?.trim() || null,
        chief_complaints?.trim() || null,
        diagnosis?.trim() || null,
        treatment_plan?.trim() || null,
        prescribed_medications?.trim() || null,
        discharge_date || null,
        current_medical_condition?.trim() || null,
      ],
    );

    return res.status(201).json({
      status: "SUCCESS",
      message: "Medical visit created successfully.",
      visit: result.rows[0],
    });
  } catch (error) {
    console.error("Create medical visit failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to create medical visit.",
    });
  }
};
// Get the latest vital sign reading for a patient
const getLatestPatientReading = async (req, res) => {
  const { patientId } = req.params;

  if (!/^\d+$/.test(patientId) || BigInt(patientId) <= 0n) {
    return res.status(400).json({
      status: "ERROR",
      message: "Invalid patient ID.",
    });
  }

  try {
    const patientResult = await pool.query(
      `
      SELECT 1
      FROM medical_visits
      WHERE patient_id = $1
        AND doctor_id = $2
      LIMIT 1
      `,
      [patientId, req.user.id],
    );

    if (patientResult.rows.length === 0) {
      return res.status(404).json({
        status: "ERROR",
        message: "Patient not found.",
      });
    }

    const result = await pool.query(
      `
      SELECT
        vsr.id,
        vsr.patient_id,
        vsr.device_id,
        vsr.visit_id,
        vsr.heart_rate,
        vsr.spo2,
        vsr.temperature,
        vsr.ecg_file_reference,
        vsr.recorded_at,
        vsr.received_at
      FROM vital_sign_readings vsr
      WHERE vsr.patient_id = $1
      ORDER BY vsr.recorded_at DESC, vsr.id DESC
      LIMIT 1
      `,
      [patientId],
    );

    return res.status(200).json({
      status: "SUCCESS",
      latestReading: result.rows[0] || null,
    });
  } catch (error) {
    console.error("Get latest patient reading failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to retrieve the latest vital sign reading.",
    });
  }
};

// Mark multiple active patients as recovered
const markPatientsRecovered = async (req, res) => {
  const { patientIds } = req.body;

  if (
    !Array.isArray(patientIds) ||
    patientIds.length === 0 ||
    !patientIds.every((id) => /^\d+$/.test(String(id)) && BigInt(id) > 0n)
  ) {
    return res.status(400).json({
      status: "ERROR",
      message: "Please provide a valid list of patient IDs.",
    });
  }

  const uniqueIds = [...new Set(patientIds.map(String))];

  let client;

  try {
    client = await pool.connect();
    await client.query("BEGIN");

    const result = await client.query(
      `
      UPDATE medical_visits
      SET
        status = 'recovered',
        recovered_at = NOW()
      WHERE doctor_id = $1
        AND patient_id = ANY($2::bigint[])
        AND status = 'active'
      RETURNING patient_id
      `,
      [req.user.id, uniqueIds],
    );

    const recoveredIds = [
      ...new Set(result.rows.map((row) => String(row.patient_id))),
    ];

    if (recoveredIds.length !== uniqueIds.length) {
      await client.query("ROLLBACK");

      return res.status(400).json({
        status: "ERROR",
        message:
          "One or more patients were not found among your active patients. No changes were made.",
      });
    }

    await client.query("COMMIT");

    return res.status(200).json({
      status: "SUCCESS",
      message: "Patients marked as recovered successfully.",
      recoveredCount: recoveredIds.length,
      patientIds: recoveredIds,
    });
  } catch (error) {
    if (client) {
      await client.query("ROLLBACK");
    }

    console.error("Mark patients recovered failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to update patient recovery status.",
    });
  } finally {
    if (client) {
      client.release();
    }
  }
};

// Get recovered patients associated with the authenticated doctor
const getArchivedPatients = async (req, res) => {
  try {
    const result = await pool.query(
      `
      SELECT DISTINCT ON (p.id)
        p.id,
        p.patient_code,
        p.full_name,
        p.date_of_birth,
        p.gender,
        p.phone_number,
        p.emergency_contact_phone,
        p.blood_type,
        p.allergies,
        p.medical_history,
        p.initial_case_description,
        p.created_at,
        mv.id AS visit_id,
        mv.visit_date,
        mv.recovered_at,
        mv.status
      FROM patients p
      INNER JOIN medical_visits mv
        ON mv.patient_id = p.id
      WHERE mv.doctor_id = $1
        AND mv.status = 'recovered'
      ORDER BY p.id, mv.recovered_at DESC
      `,
      [req.user.id],
    );

    return res.status(200).json({
      status: "SUCCESS",
      count: result.rows.length,
      patients: result.rows,
    });
  } catch (error) {
    console.error("Get archived patients failed:", error.message);

    return res.status(500).json({
      status: "ERROR",
      message: "Unable to retrieve patients.",
    });
  }
};

module.exports = {
  getAllPatients,
  createPatient,
  getPatientVisits,
  createMedicalVisit,
  getLatestPatientReading,
  markPatientsRecovered,
  getArchivedPatients,
};
