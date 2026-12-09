-- ===================================================================
-- FIX: FARIDAH BINTI HASAN Duplicate Payslip Issue
-- Database: FWGServerDB
-- ===================================================================
-- ⚠️ CHECK_DUPLICATE_PAYSLIP.sql முதல்ல run பண்ணி confirm பண்ணு!
-- ⚠️ Run பண்ற முன் BACKUP எடுத்துக்கோ!
-- ===================================================================

-- Step 1: Preview — Nov 2026 period-ல duplicate இருக்கிற எல்லா employees
-- (இந்தை run பண்ணி confirm பண்ணு, delete பண்ணலை)
WITH DuplicatePayslips AS (
    SELECT 
        ps.ID           AS PaySlipID,
        ps.EmployeeID,
        e.EMP_NAME,
        e.EMP_IC_NEW    AS IC_Number,
        ps.Period,
        ps.BasicSalary,
        ps.LastUpdate,
        ROW_NUMBER() OVER (
            PARTITION BY ps.EmployeeID, ps.Period
            ORDER BY ps.ID DESC   -- Latest ID = keep
        ) AS RowNum
    FROM PaySlip ps
    INNER JOIN Employee e ON e.EMP_ID = ps.EmployeeID
    WHERE MONTH(ps.Period) = 11
      AND YEAR(ps.Period)  = 2026
)
SELECT 
    PaySlipID,
    EmployeeID,
    EMP_NAME,
    IC_Number,
    Period,
    BasicSalary,
    LastUpdate,
    CASE WHEN RowNum = 1 THEN 'KEEP (Latest)' ELSE 'WILL BE DELETED' END AS Action
FROM DuplicatePayslips
WHERE EmployeeID IN (
    -- Only show employees with duplicates
    SELECT EmployeeID FROM PaySlip
    WHERE MONTH(Period) = 11 AND YEAR(Period) = 2026
    GROUP BY EmployeeID, Period
    HAVING COUNT(*) > 1
)
ORDER BY EMP_NAME, PaySlipID;


-- ===================================================================
-- ⚠️⚠️⚠️ ACTUAL DELETE — Confirm preview result-ஐ பார்த்த பிறகு மட்டும் run பண்ணு
-- ===================================================================
/*
-- BACKUP பண்ணு (SSMS-ல run):
BACKUP DATABASE FWGServerDB 
TO DISK = 'C:\Backup\FWGServerDB_Before_PayslipFix.bak'
WITH FORMAT, INIT;

-- DELETE duplicate payslips (keep latest ID per employee per period)
WITH DuplicatePayslips AS (
    SELECT 
        ps.ID AS PaySlipID,
        ROW_NUMBER() OVER (
            PARTITION BY ps.EmployeeID, ps.Period
            ORDER BY ps.ID DESC   -- Latest ID = keep
        ) AS RowNum
    FROM PaySlip ps
    WHERE MONTH(ps.Period) = 11
      AND YEAR(ps.Period)  = 2026
)
DELETE FROM PaySlip
WHERE ID IN (
    SELECT PaySlipID 
    FROM DuplicatePayslips 
    WHERE RowNum > 1
);

-- Verify — 0 rows வரணும்:
SELECT EmployeeID, Period, COUNT(*) AS Cnt
FROM PaySlip
WHERE MONTH(Period) = 11 AND YEAR(Period) = 2026
GROUP BY EmployeeID, Period
HAVING COUNT(*) > 1;
*/

-- ===================================================================
-- ALTERNATIVE: FARIDAH மட்டும் fix பண்ண (safer)
-- ===================================================================
/*
-- Preview:
SELECT ps.ID, ps.EmployeeID, ps.Period, ps.BasicSalary, ps.LastUpdate
FROM PaySlip ps
INNER JOIN Employee e ON e.EMP_ID = ps.EmployeeID
WHERE e.EMP_NAME LIKE '%FARIDAH%BINTI%HASAN%'
  AND MONTH(ps.Period) = 11
  AND YEAR(ps.Period) = 2026
ORDER BY ps.ID;

-- Delete older duplicate (replace <OLDER_ID> with actual PaySlipID from above):
DELETE FROM PaySlip WHERE ID = <OLDER_ID>;
*/
