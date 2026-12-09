-- ===================================================================
-- FIX: FARIDAH BINTI HASAN — EmployeeSalaryDetails Duplicate
-- Employee: FWGG001927 | EMP_ID: 2461
-- Database: FWGServerDB
-- ===================================================================
-- ROOT CAUSE: EmployeeSalaryDetails-ல FWGG001927-க்கு 2 rows இருக்கு.
-- Crystal Report Employee JOIN EmployeeSalaryDetails → 2 rows match →
-- Report-ல FARIDAH 2 times காட்டுது.
-- ===================================================================

-- ===================================================================
-- STEP 1: Confirm duplicate — exact rows பார்
-- ===================================================================
SELECT 
    *
FROM EmployeeSalaryDetails
WHERE EMPFL_CODE = 'FWGG001927'
ORDER BY EMPFL_CODE;

-- ===================================================================
-- STEP 2: Check if there is a primary key / ID column to identify rows
-- ===================================================================
SELECT 
    COLUMN_NAME, 
    DATA_TYPE, 
    ORDINAL_POSITION
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'EmployeeSalaryDetails'
ORDER BY ORDINAL_POSITION;

-- ===================================================================
-- After running Step 1 & 2:
-- Note down the primary key column name (e.g., ID, EMPFL_ID, etc.)
-- and the two row IDs, then run the DELETE below.
-- ===================================================================

-- ===================================================================
-- STEP 3: DELETE the duplicate (keep one row, delete older/duplicate)
-- ⚠️ Uncomment ONLY after confirming primary key column name from Step 2
-- ===================================================================
/*
-- Option A: If primary key column is "ID" — delete the smaller (older) ID:
DELETE FROM EmployeeSalaryDetails
WHERE EMPFL_CODE = 'FWGG001927'
  AND ID = (
      SELECT MIN(ID) 
      FROM EmployeeSalaryDetails 
      WHERE EMPFL_CODE = 'FWGG001927'
  );

-- Option B: If primary key column name is different — replace "ID" below:
-- DELETE FROM EmployeeSalaryDetails
-- WHERE EMPFL_CODE = 'FWGG001927'
--   AND <PK_COLUMN> = <SMALLER_VALUE>;
*/

-- ===================================================================
-- STEP 4: Verify — should return exactly 1 row
-- ===================================================================
/*
SELECT * FROM EmployeeSalaryDetails WHERE EMPFL_CODE = 'FWGG001927';
*/

-- ===================================================================
-- STEP 5: Check all employees with duplicate EmployeeSalaryDetails
--         (fix others too if any)
-- ===================================================================
SELECT 
    EMPFL_CODE,
    COUNT(*) AS DuplicateCount
FROM EmployeeSalaryDetails
GROUP BY EMPFL_CODE
HAVING COUNT(*) > 1
ORDER BY DuplicateCount DESC;
