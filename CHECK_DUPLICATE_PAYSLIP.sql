-- ===================================================================
-- FARIDAH BINTI HASAN Duplicate Issue — Live DB Check
-- Database: FWGServerDB
-- ===================================================================

-- Step 1: Check Employee table-ல FARIDAH இருக்கா (actual column names)
SELECT 
    EMP_ID,
    EMP_CODE,
    EMP_NAME,
    EMP_IC_NEW      AS IC_Number,
    EMP_BRANCH_CODE AS Branch,
    EMP_ROLE        AS EmployeeType
FROM Employee
WHERE EMP_NAME LIKE '%FARIDAH%BINTI%HASAN%'
ORDER BY EMP_ID;

-- ===================================================================
-- Step 2: PaySlip table-ல FARIDAH-க்கு entries பார் (Nov 2026)
-- ===================================================================
SELECT 
    ps.ID           AS PaySlipID,
    ps.EmployeeID,
    e.EMP_NAME,
    e.EMP_IC_NEW    AS IC_Number,
    ps.Period,
    ps.BasicSalary,
    ps.SalaryPayMode,
    ps.LastUpdate
FROM PaySlip ps
INNER JOIN Employee e ON e.EMP_ID = ps.EmployeeID
WHERE e.EMP_NAME LIKE '%FARIDAH%BINTI%HASAN%'
  AND MONTH(ps.Period) = 11
  AND YEAR(ps.Period)  = 2026
ORDER BY ps.ID;

-- ===================================================================
-- Step 3: Same employee-க்கு same period-ல duplicate இருக்கா? 
--         (இது return பண்ணினா → DUPLICATE CONFIRMED!)
-- ===================================================================
SELECT 
    ps.EmployeeID,
    e.EMP_NAME,
    e.EMP_IC_NEW    AS IC_Number,
    ps.Period,
    COUNT(*)        AS DuplicateCount
FROM PaySlip ps
INNER JOIN Employee e ON e.EMP_ID = ps.EmployeeID
WHERE MONTH(ps.Period) = 11
  AND YEAR(ps.Period)  = 2026
GROUP BY ps.EmployeeID, e.EMP_NAME, e.EMP_IC_NEW, ps.Period
HAVING COUNT(*) > 1
ORDER BY DuplicateCount DESC;

-- ===================================================================
-- Step 4: EmploymentDetails check (EMPPAY columns)
-- ===================================================================
SELECT 
    ed.EMPPAY_CODE,
    e.EMP_NAME,
    e.EMP_IC_NEW        AS IC_Number,
    ed.EMPPAY_DATE_JOINED,
    ed.EMPPAY_BASIC_RATE,
    ed.EMPPAY_DATE_RESIGNED
FROM EmploymentDetails ed
INNER JOIN Employee e ON e.EMP_CODE = ed.EMPPAY_CODE
WHERE e.EMP_NAME LIKE '%FARIDAH%BINTI%HASAN%';

-- ===================================================================
-- Step 5: EmployeeSalaryDetails check (EMPFL columns)
-- ===================================================================
SELECT 
    esd.EMPFL_CODE,
    e.EMP_NAME,
    e.EMP_IC_NEW    AS IC_Number,
    esd.EMPFL_BANK,
    esd.EMPFL_BK_ACCNO,
    esd.PAYMODE,
    esd.EPFDETECT,
    esd.SOCSODETECT
FROM EmployeeSalaryDetails esd
INNER JOIN Employee e ON e.EMP_CODE = esd.EMPFL_CODE
WHERE e.EMP_NAME LIKE '%FARIDAH%BINTI%HASAN%';

-- ===================================================================
-- RESULTS GUIDE:
--   Step 1: FARIDAH-ன் EMP_ID கிடைக்கும்
--   Step 2: Nov 2026 payslip records காட்டும்
--   Step 3: 2 or more rows வந்தால் → DUPLICATE இருக்கு  ❌
--           0 rows வந்தால் → Payslip duplicate இல்லை ✅
--              (Crystal Report .rpt JOIN issue-ஆ இருக்கலாம்)
-- ===================================================================
