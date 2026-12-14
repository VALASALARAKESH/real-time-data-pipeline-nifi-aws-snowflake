-- Run in an isolated demo account/schema with a suitably privileged project role.
CREATE DATABASE IF NOT EXISTS SCD_DEMO;
CREATE SCHEMA IF NOT EXISTS SCD_DEMO.SCD2;
USE SCHEMA SCD_DEMO.SCD2;
CREATE TABLE IF NOT EXISTS customer_raw (
    customer_id NUMBER NOT NULL, first_name VARCHAR,
    last_name VARCHAR,
    email VARCHAR,
    street VARCHAR,
    city VARCHAR,
    state VARCHAR,
    country VARCHAR,
    source_version NUMBER NOT NULL, source_file VARCHAR, source_row NUMBER
);
CREATE TABLE IF NOT EXISTS customer (
    customer_id NUMBER NOT NULL, first_name VARCHAR,
    last_name VARCHAR,
    email VARCHAR,
    street VARCHAR,
    city VARCHAR,
    state VARCHAR,
    country VARCHAR,
    source_version NUMBER NOT NULL, update_timestamp TIMESTAMP_NTZ NOT NULL
);
CREATE TABLE IF NOT EXISTS customer_history (
    customer_id NUMBER NOT NULL, first_name VARCHAR,
    last_name VARCHAR,
    email VARCHAR,
    street VARCHAR,
    city VARCHAR,
    state VARCHAR,
    country VARCHAR,
    source_version NUMBER NOT NULL, start_time TIMESTAMP_NTZ NOT NULL,
    end_time TIMESTAMP_NTZ, is_current BOOLEAN NOT NULL
);
CREATE STREAM IF NOT EXISTS customer_raw_changes ON TABLE customer_raw APPEND_ONLY = TRUE;
CREATE STREAM IF NOT EXISTS customer_table_changes ON TABLE customer;
