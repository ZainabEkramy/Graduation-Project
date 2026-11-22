--
-- PostgreSQL database dump
--

-- Dumped from database version 18.7
-- Dumped by pg_dump version 18.7

-- Started on 2026-11-21 19:00:38

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 2 (class 3079 OID 16800)
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- TOC entry 5467 (class 0 OID 0)
-- Dependencies: 2
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: 
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


--
-- TOC entry 272 (class 1255 OID 17568)
-- Name: prevent_invalid_assignment_update(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.prevent_invalid_assignment_update() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM vital_sign_readings vr
        WHERE vr.assignment_id = OLD.id
          AND (
              vr.received_at < NEW.assigned_at
              OR (
                  NEW.unassigned_at IS NOT NULL
                  AND vr.received_at >= NEW.unassigned_at
              )
          )
    ) THEN
        RAISE EXCEPTION
            'Cannot modify assignment period: existing readings would become invalid.';
    END IF;

    RETURN NEW;
END;
$$;


ALTER FUNCTION public.prevent_invalid_assignment_update() OWNER TO postgres;

--
-- TOC entry 422 (class 1255 OID 17562)
-- Name: validate_reading_assignment(); Type: FUNCTION; Schema: public; Owner: postgres
--

CREATE FUNCTION public.validate_reading_assignment() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE
    assignment_record device_assignments%ROWTYPE;
BEGIN
    SELECT *
    INTO assignment_record
    FROM device_assignments
    WHERE id = NEW.assignment_id
    FOR UPDATE;

    IF NOT FOUND
       OR assignment_record.device_id <> NEW.device_id
       OR assignment_record.patient_id <> NEW.patient_id
       OR NEW.received_at < assignment_record.assigned_at
       OR (
           assignment_record.unassigned_at IS NOT NULL
           AND NEW.received_at >= assignment_record.unassigned_at
       )
    THEN
        RAISE EXCEPTION
            'Invalid device assignment: reading received outside the assignment period.';
    END IF;

    RETURN NEW;
END;
$$;


ALTER FUNCTION public.validate_reading_assignment() OWNER TO postgres;

SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- TOC entry 242 (class 1259 OID 16620)
-- Name: ai_detection_results; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.ai_detection_results (
    id bigint NOT NULL,
    security_event_id bigint,
    reading_id bigint,
    model_name character varying(150) NOT NULL,
    model_version character varying(50),
    detection_type character varying(100) NOT NULL,
    prediction character varying(150),
    confidence_score numeric(6,5),
    explanation text,
    detected_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT ai_detection_results_confidence_score_check CHECK (((confidence_score IS NULL) OR ((confidence_score >= (0)::numeric) AND (confidence_score <= (1)::numeric))))
);


ALTER TABLE public.ai_detection_results OWNER TO postgres;

--
-- TOC entry 241 (class 1259 OID 16619)
-- Name: ai_detection_results_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.ai_detection_results ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.ai_detection_results_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 250 (class 1259 OID 16711)
-- Name: audit_logs; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.audit_logs (
    id bigint NOT NULL,
    user_id bigint,
    action character varying(150) NOT NULL,
    entity_type character varying(100),
    entity_id bigint,
    ip_address inet,
    details jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.audit_logs OWNER TO postgres;

--
-- TOC entry 249 (class 1259 OID 16710)
-- Name: audit_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.audit_logs ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.audit_logs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 236 (class 1259 OID 16546)
-- Name: device_assignments; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.device_assignments (
    id bigint NOT NULL,
    device_id bigint NOT NULL,
    patient_id bigint NOT NULL,
    assigned_at timestamp with time zone DEFAULT now() NOT NULL,
    unassigned_at timestamp with time zone,
    CONSTRAINT device_assignments_check CHECK (((unassigned_at IS NULL) OR (unassigned_at >= assigned_at)))
);


ALTER TABLE public.device_assignments OWNER TO postgres;

--
-- TOC entry 235 (class 1259 OID 16545)
-- Name: device_assignments_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.device_assignments ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.device_assignments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 234 (class 1259 OID 16528)
-- Name: device_credentials; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.device_credentials (
    id bigint NOT NULL,
    device_id bigint NOT NULL,
    credential_hash text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone,
    revoked_at timestamp with time zone
);


ALTER TABLE public.device_credentials OWNER TO postgres;

--
-- TOC entry 233 (class 1259 OID 16527)
-- Name: device_credentials_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.device_credentials ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.device_credentials_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 232 (class 1259 OID 16507)
-- Name: devices; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.devices (
    id bigint NOT NULL,
    device_code character varying(100) NOT NULL,
    device_name character varying(150) NOT NULL,
    device_type character varying(100) NOT NULL,
    firmware_version character varying(50),
    mqtt_client_id character varying(150),
    status character varying(30) DEFAULT 'offline'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT devices_status_check CHECK (((status)::text = ANY ((ARRAY['online'::character varying, 'offline'::character varying, 'isolated'::character varying, 'maintenance'::character varying])::text[])))
);


ALTER TABLE public.devices OWNER TO postgres;

--
-- TOC entry 231 (class 1259 OID 16506)
-- Name: devices_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.devices ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.devices_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 256 (class 1259 OID 17577)
-- Name: doctor_profiles; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.doctor_profiles (
    user_id bigint NOT NULL,
    phone character varying(20) NOT NULL,
    specialty character varying(100) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.doctor_profiles OWNER TO postgres;

--
-- TOC entry 226 (class 1259 OID 16445)
-- Name: email_verification_tokens; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.email_verification_tokens (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    token_hash text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.email_verification_tokens OWNER TO postgres;

--
-- TOC entry 225 (class 1259 OID 16444)
-- Name: email_verification_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.email_verification_tokens ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.email_verification_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 255 (class 1259 OID 16766)
-- Name: incident_events; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.incident_events (
    incident_id bigint NOT NULL,
    security_event_id bigint NOT NULL,
    linked_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.incident_events OWNER TO postgres;

--
-- TOC entry 244 (class 1259 OID 16644)
-- Name: incidents; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.incidents (
    id bigint NOT NULL,
    title character varying(200) NOT NULL,
    description text,
    severity character varying(20) NOT NULL,
    status character varying(30) DEFAULT 'open'::character varying NOT NULL,
    assigned_to bigint,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    resolved_at timestamp with time zone,
    CONSTRAINT incidents_severity_check CHECK (((severity)::text = ANY ((ARRAY['low'::character varying, 'medium'::character varying, 'high'::character varying, 'critical'::character varying])::text[]))),
    CONSTRAINT incidents_status_check CHECK (((status)::text = ANY ((ARRAY['open'::character varying, 'investigating'::character varying, 'contained'::character varying, 'resolved'::character varying, 'closed'::character varying])::text[])))
);


ALTER TABLE public.incidents OWNER TO postgres;

--
-- TOC entry 243 (class 1259 OID 16643)
-- Name: incidents_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.incidents ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.incidents_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 230 (class 1259 OID 16481)
-- Name: medical_visits; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.medical_visits (
    id bigint NOT NULL,
    patient_id bigint NOT NULL,
    doctor_id bigint NOT NULL,
    visit_date timestamp with time zone DEFAULT now() NOT NULL,
    status character varying(30) DEFAULT 'active'::character varying NOT NULL,
    notes text,
    recovered_at timestamp with time zone,
    admission_date date DEFAULT CURRENT_DATE,
    department character varying(150),
    chief_complaints text,
    diagnosis text,
    treatment_plan text,
    prescribed_medications text,
    discharge_date date,
    current_medical_condition text,
    CONSTRAINT medical_visits_status_check CHECK (((status)::text = ANY ((ARRAY['active'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'recovered'::character varying])::text[])))
);


ALTER TABLE public.medical_visits OWNER TO postgres;

--
-- TOC entry 229 (class 1259 OID 16480)
-- Name: medical_visits_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.medical_visits ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.medical_visits_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 252 (class 1259 OID 16728)
-- Name: notifications; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.notifications (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    title character varying(200) NOT NULL,
    message text NOT NULL,
    notification_type character varying(50),
    is_read boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.notifications OWNER TO postgres;

--
-- TOC entry 251 (class 1259 OID 16727)
-- Name: notifications_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.notifications ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.notifications_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 258 (class 1259 OID 17612)
-- Name: password_reset_tokens; Type: TABLE; Schema: public; Owner: hisn_app
--

CREATE TABLE public.password_reset_tokens (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    token_hash text NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.password_reset_tokens OWNER TO hisn_app;

--
-- TOC entry 257 (class 1259 OID 17611)
-- Name: password_reset_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: hisn_app
--

CREATE SEQUENCE public.password_reset_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.password_reset_tokens_id_seq OWNER TO hisn_app;

--
-- TOC entry 5488 (class 0 OID 0)
-- Dependencies: 257
-- Name: password_reset_tokens_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: hisn_app
--

ALTER SEQUENCE public.password_reset_tokens_id_seq OWNED BY public.password_reset_tokens.id;


--
-- TOC entry 228 (class 1259 OID 16466)
-- Name: patients; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.patients (
    id bigint NOT NULL,
    patient_code character varying(50) NOT NULL,
    full_name character varying(150) NOT NULL,
    date_of_birth date,
    gender character varying(20),
    medical_notes text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    phone_number character varying(30),
    emergency_contact_phone character varying(30),
    blood_type character varying(5),
    allergies text,
    medical_history text,
    initial_case_description text
);


ALTER TABLE public.patients OWNER TO postgres;

--
-- TOC entry 227 (class 1259 OID 16465)
-- Name: patients_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.patients ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.patients_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 259 (class 1259 OID 17637)
-- Name: patients_patient_code_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

CREATE SEQUENCE public.patients_patient_code_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


ALTER SEQUENCE public.patients_patient_code_seq OWNER TO postgres;

--
-- TOC entry 254 (class 1259 OID 16749)
-- Name: reports; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.reports (
    id bigint NOT NULL,
    created_by bigint,
    report_type character varying(100) NOT NULL,
    title character varying(200) NOT NULL,
    file_reference text,
    report_data jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.reports OWNER TO postgres;

--
-- TOC entry 253 (class 1259 OID 16748)
-- Name: reports_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.reports ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.reports_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 248 (class 1259 OID 16686)
-- Name: response_actions; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.response_actions (
    id bigint NOT NULL,
    incident_id bigint,
    device_id bigint,
    action_type character varying(100) NOT NULL,
    action_status character varying(30) DEFAULT 'pending'::character varying NOT NULL,
    reason text,
    executed_at timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT response_actions_action_status_check CHECK (((action_status)::text = ANY ((ARRAY['pending'::character varying, 'executing'::character varying, 'completed'::character varying, 'failed'::character varying])::text[])))
);


ALTER TABLE public.response_actions OWNER TO postgres;

--
-- TOC entry 247 (class 1259 OID 16685)
-- Name: response_actions_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.response_actions ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.response_actions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 221 (class 1259 OID 16390)
-- Name: roles; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.roles (
    id bigint NOT NULL,
    name character varying(50) NOT NULL,
    description text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.roles OWNER TO postgres;

--
-- TOC entry 220 (class 1259 OID 16389)
-- Name: roles_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.roles ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.roles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 240 (class 1259 OID 16601)
-- Name: security_events; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.security_events (
    id bigint NOT NULL,
    device_id bigint,
    event_type character varying(100) NOT NULL,
    severity character varying(20) NOT NULL,
    source_ip inet,
    description text,
    event_data jsonb,
    detected_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT security_events_severity_check CHECK (((severity)::text = ANY ((ARRAY['low'::character varying, 'medium'::character varying, 'high'::character varying, 'critical'::character varying])::text[])))
);


ALTER TABLE public.security_events OWNER TO postgres;

--
-- TOC entry 239 (class 1259 OID 16600)
-- Name: security_events_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.security_events ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.security_events_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 246 (class 1259 OID 16669)
-- Name: security_policies; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.security_policies (
    id bigint NOT NULL,
    policy_name character varying(150) NOT NULL,
    description text,
    policy_rules jsonb NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.security_policies OWNER TO postgres;

--
-- TOC entry 245 (class 1259 OID 16668)
-- Name: security_policies_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.security_policies ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.security_policies_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 224 (class 1259 OID 16425)
-- Name: user_roles; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.user_roles (
    user_id bigint NOT NULL,
    role_id bigint NOT NULL,
    assigned_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.user_roles OWNER TO postgres;

--
-- TOC entry 223 (class 1259 OID 16404)
-- Name: users; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    full_name character varying(150) NOT NULL,
    email character varying(255) NOT NULL,
    password_hash text NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    email_verified boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


ALTER TABLE public.users OWNER TO postgres;

--
-- TOC entry 222 (class 1259 OID 16403)
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.users ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 238 (class 1259 OID 16568)
-- Name: vital_sign_readings; Type: TABLE; Schema: public; Owner: postgres
--

CREATE TABLE public.vital_sign_readings (
    id bigint NOT NULL,
    device_id bigint NOT NULL,
    patient_id bigint NOT NULL,
    visit_id bigint,
    heart_rate numeric(6,2),
    spo2 numeric(5,2),
    temperature numeric(5,2),
    ecg_file_reference text,
    recorded_at timestamp with time zone DEFAULT now() NOT NULL,
    received_at timestamp with time zone DEFAULT now() NOT NULL,
    assignment_id bigint NOT NULL,
    CONSTRAINT vital_sign_readings_heart_rate_check CHECK (((heart_rate IS NULL) OR (heart_rate >= (0)::numeric))),
    CONSTRAINT vital_sign_readings_spo2_check CHECK (((spo2 IS NULL) OR ((spo2 >= (0)::numeric) AND (spo2 <= (100)::numeric)))),
    CONSTRAINT vital_sign_readings_temperature_check CHECK (((temperature IS NULL) OR ((temperature >= ('-55'::integer)::numeric) AND (temperature <= (125)::numeric))))
);


ALTER TABLE public.vital_sign_readings OWNER TO postgres;

--
-- TOC entry 237 (class 1259 OID 16567)
-- Name: vital_sign_readings_id_seq; Type: SEQUENCE; Schema: public; Owner: postgres
--

ALTER TABLE public.vital_sign_readings ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.vital_sign_readings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- TOC entry 5178 (class 2604 OID 17615)
-- Name: password_reset_tokens id; Type: DEFAULT; Schema: public; Owner: hisn_app
--

ALTER TABLE ONLY public.password_reset_tokens ALTER COLUMN id SET DEFAULT nextval('public.password_reset_tokens_id_seq'::regclass);


--
-- TOC entry 5250 (class 2606 OID 16632)
-- Name: ai_detection_results ai_detection_results_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.ai_detection_results
    ADD CONSTRAINT ai_detection_results_pkey PRIMARY KEY (id);


--
-- TOC entry 5267 (class 2606 OID 16721)
-- Name: audit_logs audit_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_pkey PRIMARY KEY (id);


--
-- TOC entry 5228 (class 2606 OID 16556)
-- Name: device_assignments device_assignments_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_assignments
    ADD CONSTRAINT device_assignments_pkey PRIMARY KEY (id);


--
-- TOC entry 5225 (class 2606 OID 16539)
-- Name: device_credentials device_credentials_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_credentials
    ADD CONSTRAINT device_credentials_pkey PRIMARY KEY (id);


--
-- TOC entry 5219 (class 2606 OID 16524)
-- Name: devices devices_device_code_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT devices_device_code_key UNIQUE (device_code);


--
-- TOC entry 5221 (class 2606 OID 16526)
-- Name: devices devices_mqtt_client_id_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT devices_mqtt_client_id_key UNIQUE (mqtt_client_id);


--
-- TOC entry 5223 (class 2606 OID 16522)
-- Name: devices devices_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.devices
    ADD CONSTRAINT devices_pkey PRIMARY KEY (id);


--
-- TOC entry 5280 (class 2606 OID 17588)
-- Name: doctor_profiles doctor_profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.doctor_profiles
    ADD CONSTRAINT doctor_profiles_pkey PRIMARY KEY (user_id);


--
-- TOC entry 5203 (class 2606 OID 16457)
-- Name: email_verification_tokens email_verification_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_verification_tokens
    ADD CONSTRAINT email_verification_tokens_pkey PRIMARY KEY (id);


--
-- TOC entry 5205 (class 2606 OID 16459)
-- Name: email_verification_tokens email_verification_tokens_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_verification_tokens
    ADD CONSTRAINT email_verification_tokens_token_hash_key UNIQUE (token_hash);


--
-- TOC entry 5278 (class 2606 OID 16774)
-- Name: incident_events incident_events_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.incident_events
    ADD CONSTRAINT incident_events_pkey PRIMARY KEY (incident_id, security_event_id);


--
-- TOC entry 5257 (class 2606 OID 16659)
-- Name: incidents incidents_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.incidents
    ADD CONSTRAINT incidents_pkey PRIMARY KEY (id);


--
-- TOC entry 5215 (class 2606 OID 16495)
-- Name: medical_visits medical_visits_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.medical_visits
    ADD CONSTRAINT medical_visits_pkey PRIMARY KEY (id);


--
-- TOC entry 5272 (class 2606 OID 16742)
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- TOC entry 5284 (class 2606 OID 17625)
-- Name: password_reset_tokens password_reset_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: hisn_app
--

ALTER TABLE ONLY public.password_reset_tokens
    ADD CONSTRAINT password_reset_tokens_pkey PRIMARY KEY (id);


--
-- TOC entry 5286 (class 2606 OID 17627)
-- Name: password_reset_tokens password_reset_tokens_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: hisn_app
--

ALTER TABLE ONLY public.password_reset_tokens
    ADD CONSTRAINT password_reset_tokens_token_hash_key UNIQUE (token_hash);


--
-- TOC entry 5208 (class 2606 OID 16479)
-- Name: patients patients_patient_code_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.patients
    ADD CONSTRAINT patients_patient_code_key UNIQUE (patient_code);


--
-- TOC entry 5210 (class 2606 OID 16477)
-- Name: patients patients_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.patients
    ADD CONSTRAINT patients_pkey PRIMARY KEY (id);


--
-- TOC entry 5231 (class 2606 OID 17527)
-- Name: device_assignments prevent_device_assignment_overlap; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_assignments
    ADD CONSTRAINT prevent_device_assignment_overlap EXCLUDE USING gist (device_id WITH =, tstzrange(assigned_at, unassigned_at, '[)'::text) WITH &&);


--
-- TOC entry 5233 (class 2606 OID 17561)
-- Name: device_assignments prevent_patient_assignment_overlap; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_assignments
    ADD CONSTRAINT prevent_patient_assignment_overlap EXCLUDE USING gist (patient_id WITH =, tstzrange(assigned_at, unassigned_at, '[)'::text) WITH &&);


--
-- TOC entry 5275 (class 2606 OID 16760)
-- Name: reports reports_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT reports_pkey PRIMARY KEY (id);


--
-- TOC entry 5265 (class 2606 OID 16699)
-- Name: response_actions response_actions_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.response_actions
    ADD CONSTRAINT response_actions_pkey PRIMARY KEY (id);


--
-- TOC entry 5192 (class 2606 OID 16402)
-- Name: roles roles_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_name_key UNIQUE (name);


--
-- TOC entry 5194 (class 2606 OID 16400)
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- TOC entry 5248 (class 2606 OID 16613)
-- Name: security_events security_events_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_events
    ADD CONSTRAINT security_events_pkey PRIMARY KEY (id);


--
-- TOC entry 5259 (class 2606 OID 16682)
-- Name: security_policies security_policies_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_policies
    ADD CONSTRAINT security_policies_pkey PRIMARY KEY (id);


--
-- TOC entry 5261 (class 2606 OID 16684)
-- Name: security_policies security_policies_policy_name_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_policies
    ADD CONSTRAINT security_policies_policy_name_key UNIQUE (policy_name);


--
-- TOC entry 5236 (class 2606 OID 17551)
-- Name: device_assignments uq_assignment_identity_device_patient; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_assignments
    ADD CONSTRAINT uq_assignment_identity_device_patient UNIQUE (id, device_id, patient_id);


--
-- TOC entry 5217 (class 2606 OID 16794)
-- Name: medical_visits uq_visit_patient; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.medical_visits
    ADD CONSTRAINT uq_visit_patient UNIQUE (id, patient_id);


--
-- TOC entry 5201 (class 2606 OID 16433)
-- Name: user_roles user_roles_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_pkey PRIMARY KEY (user_id, role_id);


--
-- TOC entry 5196 (class 2606 OID 16424)
-- Name: users users_email_key; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_key UNIQUE (email);


--
-- TOC entry 5198 (class 2606 OID 16422)
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- TOC entry 5243 (class 2606 OID 16584)
-- Name: vital_sign_readings vital_sign_readings_pkey; Type: CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.vital_sign_readings
    ADD CONSTRAINT vital_sign_readings_pkey PRIMARY KEY (id);


--
-- TOC entry 5251 (class 1259 OID 17534)
-- Name: idx_ai_results_event; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_ai_results_event ON public.ai_detection_results USING btree (security_event_id);


--
-- TOC entry 5252 (class 1259 OID 17535)
-- Name: idx_ai_results_reading; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_ai_results_reading ON public.ai_detection_results USING btree (reading_id);


--
-- TOC entry 5253 (class 1259 OID 17536)
-- Name: idx_ai_results_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_ai_results_time ON public.ai_detection_results USING btree (detected_at DESC);


--
-- TOC entry 5229 (class 1259 OID 17544)
-- Name: idx_assignments_patient_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_assignments_patient_time ON public.device_assignments USING btree (patient_id, assigned_at DESC);


--
-- TOC entry 5268 (class 1259 OID 17541)
-- Name: idx_audit_logs_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_audit_logs_time ON public.audit_logs USING btree (created_at DESC);


--
-- TOC entry 5269 (class 1259 OID 17542)
-- Name: idx_audit_logs_user_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_audit_logs_user_time ON public.audit_logs USING btree (user_id, created_at DESC);


--
-- TOC entry 5226 (class 1259 OID 17570)
-- Name: idx_device_credentials_device; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_device_credentials_device ON public.device_credentials USING btree (device_id);


--
-- TOC entry 5206 (class 1259 OID 17571)
-- Name: idx_email_tokens_user; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_email_tokens_user ON public.email_verification_tokens USING btree (user_id);


--
-- TOC entry 5276 (class 1259 OID 17545)
-- Name: idx_incident_events_security; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_incident_events_security ON public.incident_events USING btree (security_event_id);


--
-- TOC entry 5254 (class 1259 OID 17572)
-- Name: idx_incidents_assigned_to; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_incidents_assigned_to ON public.incidents USING btree (assigned_to);


--
-- TOC entry 5255 (class 1259 OID 17537)
-- Name: idx_incidents_status; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_incidents_status ON public.incidents USING btree (status);


--
-- TOC entry 5211 (class 1259 OID 17636)
-- Name: idx_medical_visits_doctor_status; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_medical_visits_doctor_status ON public.medical_visits USING btree (doctor_id, status);


--
-- TOC entry 5270 (class 1259 OID 17540)
-- Name: idx_notifications_user_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_notifications_user_time ON public.notifications USING btree (user_id, created_at DESC);


--
-- TOC entry 5281 (class 1259 OID 17634)
-- Name: idx_password_reset_tokens_expires_at; Type: INDEX; Schema: public; Owner: hisn_app
--

CREATE INDEX idx_password_reset_tokens_expires_at ON public.password_reset_tokens USING btree (expires_at);


--
-- TOC entry 5282 (class 1259 OID 17633)
-- Name: idx_password_reset_tokens_user_id; Type: INDEX; Schema: public; Owner: hisn_app
--

CREATE INDEX idx_password_reset_tokens_user_id ON public.password_reset_tokens USING btree (user_id);


--
-- TOC entry 5238 (class 1259 OID 17576)
-- Name: idx_readings_assignment; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_readings_assignment ON public.vital_sign_readings USING btree (assignment_id);


--
-- TOC entry 5239 (class 1259 OID 17528)
-- Name: idx_readings_device_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_readings_device_time ON public.vital_sign_readings USING btree (device_id, recorded_at DESC);


--
-- TOC entry 5240 (class 1259 OID 17529)
-- Name: idx_readings_patient_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_readings_patient_time ON public.vital_sign_readings USING btree (patient_id, recorded_at DESC);


--
-- TOC entry 5241 (class 1259 OID 17530)
-- Name: idx_readings_visit; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_readings_visit ON public.vital_sign_readings USING btree (visit_id);


--
-- TOC entry 5273 (class 1259 OID 17574)
-- Name: idx_reports_created_by; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_reports_created_by ON public.reports USING btree (created_by);


--
-- TOC entry 5262 (class 1259 OID 17539)
-- Name: idx_response_actions_device; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_response_actions_device ON public.response_actions USING btree (device_id);


--
-- TOC entry 5263 (class 1259 OID 17538)
-- Name: idx_response_actions_incident; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_response_actions_incident ON public.response_actions USING btree (incident_id);


--
-- TOC entry 5244 (class 1259 OID 17532)
-- Name: idx_security_events_device_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_security_events_device_time ON public.security_events USING btree (device_id, detected_at DESC);


--
-- TOC entry 5245 (class 1259 OID 17533)
-- Name: idx_security_events_severity; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_security_events_severity ON public.security_events USING btree (severity);


--
-- TOC entry 5246 (class 1259 OID 17531)
-- Name: idx_security_events_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_security_events_time ON public.security_events USING btree (detected_at DESC);


--
-- TOC entry 5199 (class 1259 OID 17575)
-- Name: idx_user_roles_role; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_user_roles_role ON public.user_roles USING btree (role_id);


--
-- TOC entry 5212 (class 1259 OID 17573)
-- Name: idx_visits_doctor; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_visits_doctor ON public.medical_visits USING btree (doctor_id);


--
-- TOC entry 5213 (class 1259 OID 17543)
-- Name: idx_visits_patient_time; Type: INDEX; Schema: public; Owner: postgres
--

CREATE INDEX idx_visits_patient_time ON public.medical_visits USING btree (patient_id, visit_date DESC);


--
-- TOC entry 5234 (class 1259 OID 17559)
-- Name: uq_active_patient_assignment; Type: INDEX; Schema: public; Owner: postgres
--

CREATE UNIQUE INDEX uq_active_patient_assignment ON public.device_assignments USING btree (patient_id) WHERE (unassigned_at IS NULL);


--
-- TOC entry 5237 (class 1259 OID 16785)
-- Name: uq_device_assignments_one_active_device; Type: INDEX; Schema: public; Owner: postgres
--

CREATE UNIQUE INDEX uq_device_assignments_one_active_device ON public.device_assignments USING btree (device_id) WHERE (unassigned_at IS NULL);


--
-- TOC entry 5312 (class 2620 OID 17569)
-- Name: device_assignments trg_prevent_invalid_assignment_update; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER trg_prevent_invalid_assignment_update BEFORE UPDATE OF assigned_at, unassigned_at ON public.device_assignments FOR EACH ROW EXECUTE FUNCTION public.prevent_invalid_assignment_update();


--
-- TOC entry 5313 (class 2620 OID 17563)
-- Name: vital_sign_readings trg_validate_reading_assignment; Type: TRIGGER; Schema: public; Owner: postgres
--

CREATE TRIGGER trg_validate_reading_assignment BEFORE INSERT OR UPDATE OF assignment_id, device_id, patient_id, received_at ON public.vital_sign_readings FOR EACH ROW EXECUTE FUNCTION public.validate_reading_assignment();


--
-- TOC entry 5300 (class 2606 OID 16638)
-- Name: ai_detection_results ai_detection_results_reading_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.ai_detection_results
    ADD CONSTRAINT ai_detection_results_reading_id_fkey FOREIGN KEY (reading_id) REFERENCES public.vital_sign_readings(id) ON DELETE SET NULL;


--
-- TOC entry 5301 (class 2606 OID 16633)
-- Name: ai_detection_results ai_detection_results_security_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.ai_detection_results
    ADD CONSTRAINT ai_detection_results_security_event_id_fkey FOREIGN KEY (security_event_id) REFERENCES public.security_events(id) ON DELETE SET NULL;


--
-- TOC entry 5305 (class 2606 OID 16722)
-- Name: audit_logs audit_logs_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.audit_logs
    ADD CONSTRAINT audit_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5293 (class 2606 OID 16557)
-- Name: device_assignments device_assignments_device_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_assignments
    ADD CONSTRAINT device_assignments_device_id_fkey FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE RESTRICT;


--
-- TOC entry 5294 (class 2606 OID 16562)
-- Name: device_assignments device_assignments_patient_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_assignments
    ADD CONSTRAINT device_assignments_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.patients(id) ON DELETE RESTRICT;


--
-- TOC entry 5292 (class 2606 OID 16540)
-- Name: device_credentials device_credentials_device_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.device_credentials
    ADD CONSTRAINT device_credentials_device_id_fkey FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE RESTRICT;


--
-- TOC entry 5310 (class 2606 OID 17589)
-- Name: doctor_profiles doctor_profiles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.doctor_profiles
    ADD CONSTRAINT doctor_profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5289 (class 2606 OID 16460)
-- Name: email_verification_tokens email_verification_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.email_verification_tokens
    ADD CONSTRAINT email_verification_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5295 (class 2606 OID 17552)
-- Name: vital_sign_readings fk_reading_assignment_device_patient; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.vital_sign_readings
    ADD CONSTRAINT fk_reading_assignment_device_patient FOREIGN KEY (assignment_id, device_id, patient_id) REFERENCES public.device_assignments(id, device_id, patient_id) ON DELETE RESTRICT;


--
-- TOC entry 5296 (class 2606 OID 16795)
-- Name: vital_sign_readings fk_reading_visit_patient; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.vital_sign_readings
    ADD CONSTRAINT fk_reading_visit_patient FOREIGN KEY (visit_id, patient_id) REFERENCES public.medical_visits(id, patient_id) ON DELETE RESTRICT;


--
-- TOC entry 5308 (class 2606 OID 16775)
-- Name: incident_events incident_events_incident_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.incident_events
    ADD CONSTRAINT incident_events_incident_id_fkey FOREIGN KEY (incident_id) REFERENCES public.incidents(id) ON DELETE CASCADE;


--
-- TOC entry 5309 (class 2606 OID 16780)
-- Name: incident_events incident_events_security_event_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.incident_events
    ADD CONSTRAINT incident_events_security_event_id_fkey FOREIGN KEY (security_event_id) REFERENCES public.security_events(id) ON DELETE RESTRICT;


--
-- TOC entry 5302 (class 2606 OID 16660)
-- Name: incidents incidents_assigned_to_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.incidents
    ADD CONSTRAINT incidents_assigned_to_fkey FOREIGN KEY (assigned_to) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5290 (class 2606 OID 16501)
-- Name: medical_visits medical_visits_doctor_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.medical_visits
    ADD CONSTRAINT medical_visits_doctor_id_fkey FOREIGN KEY (doctor_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- TOC entry 5291 (class 2606 OID 16496)
-- Name: medical_visits medical_visits_patient_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.medical_visits
    ADD CONSTRAINT medical_visits_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.patients(id) ON DELETE RESTRICT;


--
-- TOC entry 5306 (class 2606 OID 16743)
-- Name: notifications notifications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- TOC entry 5311 (class 2606 OID 17628)
-- Name: password_reset_tokens password_reset_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: hisn_app
--

ALTER TABLE ONLY public.password_reset_tokens
    ADD CONSTRAINT password_reset_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5307 (class 2606 OID 16761)
-- Name: reports reports_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT reports_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- TOC entry 5303 (class 2606 OID 16705)
-- Name: response_actions response_actions_device_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.response_actions
    ADD CONSTRAINT response_actions_device_id_fkey FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE RESTRICT;


--
-- TOC entry 5304 (class 2606 OID 16700)
-- Name: response_actions response_actions_incident_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.response_actions
    ADD CONSTRAINT response_actions_incident_id_fkey FOREIGN KEY (incident_id) REFERENCES public.incidents(id) ON DELETE RESTRICT;


--
-- TOC entry 5299 (class 2606 OID 16614)
-- Name: security_events security_events_device_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.security_events
    ADD CONSTRAINT security_events_device_id_fkey FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE SET NULL;


--
-- TOC entry 5287 (class 2606 OID 16439)
-- Name: user_roles user_roles_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id) ON DELETE RESTRICT;


--
-- TOC entry 5288 (class 2606 OID 16434)
-- Name: user_roles user_roles_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- TOC entry 5297 (class 2606 OID 16585)
-- Name: vital_sign_readings vital_sign_readings_device_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.vital_sign_readings
    ADD CONSTRAINT vital_sign_readings_device_id_fkey FOREIGN KEY (device_id) REFERENCES public.devices(id) ON DELETE RESTRICT;


--
-- TOC entry 5298 (class 2606 OID 16590)
-- Name: vital_sign_readings vital_sign_readings_patient_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: postgres
--

ALTER TABLE ONLY public.vital_sign_readings
    ADD CONSTRAINT vital_sign_readings_patient_id_fkey FOREIGN KEY (patient_id) REFERENCES public.patients(id) ON DELETE RESTRICT;


--
-- TOC entry 5466 (class 0 OID 0)
-- Dependencies: 6
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: pg_database_owner
--

GRANT ALL ON SCHEMA public TO hisn_app;


--
-- TOC entry 5468 (class 0 OID 0)
-- Dependencies: 242
-- Name: TABLE ai_detection_results; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.ai_detection_results TO hisn_app;


--
-- TOC entry 5469 (class 0 OID 0)
-- Dependencies: 241
-- Name: SEQUENCE ai_detection_results_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.ai_detection_results_id_seq TO hisn_app;


--
-- TOC entry 5470 (class 0 OID 0)
-- Dependencies: 250
-- Name: TABLE audit_logs; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.audit_logs TO hisn_app;


--
-- TOC entry 5471 (class 0 OID 0)
-- Dependencies: 249
-- Name: SEQUENCE audit_logs_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.audit_logs_id_seq TO hisn_app;


--
-- TOC entry 5472 (class 0 OID 0)
-- Dependencies: 236
-- Name: TABLE device_assignments; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.device_assignments TO hisn_app;


--
-- TOC entry 5473 (class 0 OID 0)
-- Dependencies: 235
-- Name: SEQUENCE device_assignments_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.device_assignments_id_seq TO hisn_app;


--
-- TOC entry 5474 (class 0 OID 0)
-- Dependencies: 234
-- Name: TABLE device_credentials; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.device_credentials TO hisn_app;


--
-- TOC entry 5475 (class 0 OID 0)
-- Dependencies: 233
-- Name: SEQUENCE device_credentials_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.device_credentials_id_seq TO hisn_app;


--
-- TOC entry 5476 (class 0 OID 0)
-- Dependencies: 232
-- Name: TABLE devices; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.devices TO hisn_app;


--
-- TOC entry 5477 (class 0 OID 0)
-- Dependencies: 231
-- Name: SEQUENCE devices_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.devices_id_seq TO hisn_app;


--
-- TOC entry 5478 (class 0 OID 0)
-- Dependencies: 256
-- Name: TABLE doctor_profiles; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.doctor_profiles TO hisn_app;


--
-- TOC entry 5479 (class 0 OID 0)
-- Dependencies: 226
-- Name: TABLE email_verification_tokens; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.email_verification_tokens TO hisn_app;


--
-- TOC entry 5480 (class 0 OID 0)
-- Dependencies: 225
-- Name: SEQUENCE email_verification_tokens_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.email_verification_tokens_id_seq TO hisn_app;


--
-- TOC entry 5481 (class 0 OID 0)
-- Dependencies: 255
-- Name: TABLE incident_events; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.incident_events TO hisn_app;


--
-- TOC entry 5482 (class 0 OID 0)
-- Dependencies: 244
-- Name: TABLE incidents; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.incidents TO hisn_app;


--
-- TOC entry 5483 (class 0 OID 0)
-- Dependencies: 243
-- Name: SEQUENCE incidents_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.incidents_id_seq TO hisn_app;


--
-- TOC entry 5484 (class 0 OID 0)
-- Dependencies: 230
-- Name: TABLE medical_visits; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.medical_visits TO hisn_app;


--
-- TOC entry 5485 (class 0 OID 0)
-- Dependencies: 229
-- Name: SEQUENCE medical_visits_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.medical_visits_id_seq TO hisn_app;


--
-- TOC entry 5486 (class 0 OID 0)
-- Dependencies: 252
-- Name: TABLE notifications; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.notifications TO hisn_app;


--
-- TOC entry 5487 (class 0 OID 0)
-- Dependencies: 251
-- Name: SEQUENCE notifications_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.notifications_id_seq TO hisn_app;


--
-- TOC entry 5489 (class 0 OID 0)
-- Dependencies: 228
-- Name: TABLE patients; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.patients TO hisn_app;


--
-- TOC entry 5490 (class 0 OID 0)
-- Dependencies: 227
-- Name: SEQUENCE patients_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.patients_id_seq TO hisn_app;


--
-- TOC entry 5491 (class 0 OID 0)
-- Dependencies: 259
-- Name: SEQUENCE patients_patient_code_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.patients_patient_code_seq TO hisn_app;


--
-- TOC entry 5492 (class 0 OID 0)
-- Dependencies: 254
-- Name: TABLE reports; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.reports TO hisn_app;


--
-- TOC entry 5493 (class 0 OID 0)
-- Dependencies: 253
-- Name: SEQUENCE reports_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.reports_id_seq TO hisn_app;


--
-- TOC entry 5494 (class 0 OID 0)
-- Dependencies: 248
-- Name: TABLE response_actions; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.response_actions TO hisn_app;


--
-- TOC entry 5495 (class 0 OID 0)
-- Dependencies: 247
-- Name: SEQUENCE response_actions_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.response_actions_id_seq TO hisn_app;


--
-- TOC entry 5496 (class 0 OID 0)
-- Dependencies: 221
-- Name: TABLE roles; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.roles TO hisn_app;


--
-- TOC entry 5497 (class 0 OID 0)
-- Dependencies: 220
-- Name: SEQUENCE roles_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.roles_id_seq TO hisn_app;


--
-- TOC entry 5498 (class 0 OID 0)
-- Dependencies: 240
-- Name: TABLE security_events; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.security_events TO hisn_app;


--
-- TOC entry 5499 (class 0 OID 0)
-- Dependencies: 239
-- Name: SEQUENCE security_events_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.security_events_id_seq TO hisn_app;


--
-- TOC entry 5500 (class 0 OID 0)
-- Dependencies: 246
-- Name: TABLE security_policies; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.security_policies TO hisn_app;


--
-- TOC entry 5501 (class 0 OID 0)
-- Dependencies: 245
-- Name: SEQUENCE security_policies_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.security_policies_id_seq TO hisn_app;


--
-- TOC entry 5502 (class 0 OID 0)
-- Dependencies: 224
-- Name: TABLE user_roles; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.user_roles TO hisn_app;


--
-- TOC entry 5503 (class 0 OID 0)
-- Dependencies: 223
-- Name: TABLE users; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,REFERENCES,UPDATE ON TABLE public.users TO hisn_app;


--
-- TOC entry 5504 (class 0 OID 0)
-- Dependencies: 222
-- Name: SEQUENCE users_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.users_id_seq TO hisn_app;


--
-- TOC entry 5505 (class 0 OID 0)
-- Dependencies: 238
-- Name: TABLE vital_sign_readings; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,INSERT,UPDATE ON TABLE public.vital_sign_readings TO hisn_app;


--
-- TOC entry 5506 (class 0 OID 0)
-- Dependencies: 237
-- Name: SEQUENCE vital_sign_readings_id_seq; Type: ACL; Schema: public; Owner: postgres
--

GRANT SELECT,USAGE ON SEQUENCE public.vital_sign_readings_id_seq TO hisn_app;


--
-- TOC entry 2442 (class 826 OID 17548)
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT,USAGE ON SEQUENCES TO hisn_app;


--
-- TOC entry 2441 (class 826 OID 17547)
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: postgres
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT SELECT,INSERT,UPDATE ON TABLES TO hisn_app;


-- Completed on 2026-11-21 19:00:39

--
-- PostgreSQL database dump complete
--


