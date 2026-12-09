/*
===============================================================================
  FIX: Employee FWGG000150 Transfer — Nov 1, 2026
===============================================================================
  ISSUE:
    User changed branch from FWG002-PCH to FWG008-MUAR via Employee Master
    with effective date = 2026-11-01, but the system did not:
      1. Set OldBranch
      2. Set TransferDate to the effective date (Nov 1)
      3. Set HasTransfered = 1
      4. Close the previous EmployeeHistory row (Emp_EndDate still NULL)
      5. Create a new EmployeeHistory row for the new branch

  CURRENT STATE (WRONG):
    Employee.EMP_BRANCH_CODE     = 'FWG008-MUAR'  ✅ (changed)
    Employee.OldBranch           = NULL           ❌
    Employee.TransferDate        = 2026-07-27     ❌ (today's date, not Nov 1)
    Employee.HasTransfered       = 0              ❌
    EmployeeHistory              = 1 row (FWG002-PCH, 2022-12-15, NULL) ❌

  CORRECT STATE (AFTER THIS SCRIPT):
    Employee.OldBranch           = 'FWG002-PCH'   ✅
    Employee.TransferDate        = 2026-11-01     ✅
    Employee.HasTransfered       = 1              ✅
    EmployeeHistory old row      = (FWG002-PCH, 2022-12-15, 2026-10-31) ✅
    EmployeeHistory new row      = (FWG008-MUAR, 2026-11-01, NULL)      ✅

  ROOT CAUSE:
    Controller bug — IsBranchChanged = true ஆனாலும், OldBranch / TransferDate /
    HasTransfered set ஆகலை. Code fix பண்ணிட்டேன், புது transfers-க்கு சரியா work ஆகும்.

  HOW TO USE:
    1. Live server SQL Server Management Studio-ல open பண்ணு
    2. Database: FWGServerDB select பண்ணு
    3. இந்த script full-ஆ run பண்ணு
    4. Verify section check பண்ணு — எல்லாம் சரியா இருக்கா confirm பண்ணு

===============================================================================
*/

USE FWGServerDB;
GO

SET NOCOUNT ON;

PRINT '===============================================================================';
PRINT 'FIX: Employee FWGG000150 Transfer Correction (Nov 1, 2026)';
PRINT '===============================================================================';
PRINT '';

-- ──────────────────────────────────────────────────────────────────────────────
-- STEP 0: Verify current state (before fix)
-- ──────────────────────────────────────────────────────────────────────────────
PRINT 'STEP 0: Current state (before fix)';
PRINT '-----------------------------------';

DECLARE @EMP_ID INT = (SELECT EMP_ID FROM Employee WHERE EMP_CODE = 'FWGG000150');

IF @EMP_ID IS NULL
BEGIN
    PRINT '❌ ERROR: Employee FWGG000150 not found in database!';
    PRINT 'Script aborted.';
    RETURN;
END

PRINT 'Employee table:';
SELECT 
    EMP_ID, 
    EMP_CODE, 
    EMP_BRANCH_CODE, 
    OldBranch, 
    TransferDate, 
    HasTransfered 
FROM Employee 
WHERE EMP_CODE = 'FWGG000150';

PRINT '';
PRINT 'EmployeeHistory:';
SELECT 
    EMP_HISTORY_ID, 
    EMP_BRANCH_CODE, 
    Emp_StartDate, 
    Emp_EndDate
FROM EmployeeHistory 
WHERE EMP_ID = @EMP_ID
ORDER BY EMP_HISTORY_ID;

PRINT '';

-- ──────────────────────────────────────────────────────────────────────────────
-- STEP 1: Update Employee table transfer fields
-- ──────────────────────────────────────────────────────────────────────────────
PRINT 'STEP 1: Updating Employee table transfer fields...';
PRINT '---------------------------------------------------';

UPDATE Employee
SET 
    OldBranch       = 'FWG002-PCH',           -- previous branch
    TransferDate    = '2026-11-01',           -- effective date (Nov 1)
    HasTransfered   = 1,                      -- mark as transferred
    LASTUPDATE      = GETDATE(),
    LastUpdatedBy   = 'admin'
WHERE EMP_CODE = 'FWGG000150';

PRINT '✅ Employee transfer fields updated.';
PRINT '';

-- ──────────────────────────────────────────────────────────────────────────────
-- STEP 2: Close the previous EmployeeHistory row (end date = Oct 31, 2026)
-- ──────────────────────────────────────────────────────────────────────────────
PRINT 'STEP 2: Closing previous EmployeeHistory row...';
PRINT '------------------------------------------------';

UPDATE EmployeeHistory
SET 
    Emp_EndDate = '2026-10-31'                -- 1 day before Nov 1 transfer
WHERE EMP_ID = @EMP_ID
  AND EMP_BRANCH_CODE = 'FWG002-PCH'
  AND Emp_EndDate IS NULL;                    -- only the open row

IF @@ROWCOUNT > 0
    PRINT '✅ Previous EmployeeHistory row closed (Emp_EndDate = 2026-10-31).';
ELSE
    PRINT '⚠️  WARNING: No open EmployeeHistory row found for FWG002-PCH. Already closed?';

PRINT '';

-- ──────────────────────────────────────────────────────────────────────────────
-- STEP 3: Create new EmployeeHistory row for the new branch (FWG008-MUAR)
-- ──────────────────────────────────────────────────────────────────────────────
PRINT 'STEP 3: Creating new EmployeeHistory row for FWG008-MUAR...';
PRINT '------------------------------------------------------------';

-- Check if row already exists (avoid duplicate insert)
IF EXISTS (
    SELECT 1 FROM EmployeeHistory 
    WHERE EMP_ID = @EMP_ID 
      AND EMP_BRANCH_CODE = 'FWG008-MUAR'
      AND Emp_StartDate = '2026-11-01'
)
BEGIN
    PRINT '⚠️  Row already exists for FWG008-MUAR starting Nov 1. Skipping insert.';
END
ELSE
BEGIN
    -- Get current employee data snapshot
    DECLARE @EMP_ROLE VARCHAR(50), @EMP_CODE VARCHAR(50), @EMP_NAME VARCHAR(255);
    DECLARE @EMP_ADDRESS1 VARCHAR(255), @EMP_ADDRESS2 VARCHAR(255);
    DECLARE @EMP_POST_CODE VARCHAR(20), @EMP_TOWN VARCHAR(100), @EMP_STATE VARCHAR(100);
    DECLARE @EMP_NATIONAL VARCHAR(50), @EMP_PHONE VARCHAR(50), @EMP_HGH_EDU VARCHAR(100);
    DECLARE @EM_WORK_EXP VARCHAR(255), @EMP_DATE_OF_BIRTH DATETIME;
    DECLARE @EMP_IC_OLD VARCHAR(50), @EMP_IC_NEW VARCHAR(50), @EMP_IC_COLOR VARCHAR(20);
    DECLARE @EMP_PASSPORT_NO VARCHAR(50), @EMP_SEX VARCHAR(10), @EMP_RACE VARCHAR(50);
    DECLARE @EMP_MARTIAL_STATUS VARCHAR(50), @EMP_SPOUSE_NAME VARCHAR(255);
    DECLARE @EMP_SP_IC VARCHAR(50), @EMP_NO_CHILD INT, @EMP_SP_WORK BIT;
    DECLARE @EMP_PER_NAME_CONTACT VARCHAR(255), @EMP_CONTACT_ADDRESS1 VARCHAR(255);
    DECLARE @EMP_CONTACT_ADDRESS2 VARCHAR(255), @EMP_CONTACT_POST_CODE VARCHAR(20);
    DECLARE @EMP_CONTACT_TOWN VARCHAR(100), @EMP_CONTACT_STATE VARCHAR(100);
    DECLARE @EMP_CONTACT_TELEPHONE VARCHAR(50), @EMP_MOBILEPHONE VARCHAR(50);
    DECLARE @EMP_CITIZEN INT, @EMP_CHECKLIST INT, @EMP_CLIENT VARCHAR(50);
    DECLARE @NewSalaryStructure CHAR(1), @KDNVetting BIT;
    DECLARE @SalaryStructure1000_3h CHAR(1), @VisaExpiryDate DATETIME;
    DECLARE @PassportExpiryDate DATETIME, @FOMEMA_MedicalCheckupDate DATETIME;
    DECLARE @FOMEMA_1stAppealDate DATETIME, @FOMEMA_2ndAppealDate DATETIME;
    DECLARE @FOMEMA_NCDMonitoringDate DATETIME, @FOMEMA_ResultDate DATETIME;
    DECLARE @LastUpdatedBy VARCHAR(50);

    SELECT 
        @EMP_ROLE = EMP_ROLE,
        @EMP_CODE = EMP_CODE,
        @EMP_NAME = EMP_NAME,
        @EMP_ADDRESS1 = EMP_ADDRESS1,
        @EMP_ADDRESS2 = EMP_ADDRESS2,
        @EMP_POST_CODE = EMP_POST_CODE,
        @EMP_TOWN = EMP_TOWN,
        @EMP_STATE = EMP_STATE,
        @EMP_NATIONAL = EMP_NATIONAL,
        @EMP_PHONE = EMP_PHONE,
        @EMP_HGH_EDU = EMP_HGH_EDU,
        @EM_WORK_EXP = EM_WORK_EXP,
        @EMP_DATE_OF_BIRTH = EMP_DATE_OF_BIRTH,
        @EMP_IC_OLD = EMP_IC_OLD,
        @EMP_IC_NEW = EMP_IC_NEW,
        @EMP_IC_COLOR = EMP_IC_COLOR,
        @EMP_PASSPORT_NO = EMP_PASSPORT_NO,
        @EMP_SEX = EMP_SEX,
        @EMP_RACE = EMP_RACE,
        @EMP_MARTIAL_STATUS = EMP_MARTIAL_STATUS,
        @EMP_SPOUSE_NAME = EMP_SPOUSE_NAME,
        @EMP_SP_IC = EMP_SP_IC,
        @EMP_NO_CHILD = EMP_NO_CHILD,
        @EMP_SP_WORK = EMP_SP_WORK,
        @EMP_PER_NAME_CONTACT = EMP_PER_NAME_CONTACT,
        @EMP_CONTACT_ADDRESS1 = EMP_CONTACT_ADDRESS1,
        @EMP_CONTACT_ADDRESS2 = EMP_CONTACT_ADDRESS2,
        @EMP_CONTACT_POST_CODE = EMP_CONTACT_POST_CODE,
        @EMP_CONTACT_TOWN = EMP_CONTACT_TOWN,
        @EMP_CONTACT_STATE = EMP_CONTACT_STATE,
        @EMP_CONTACT_TELEPHONE = EMP_CONTACT_TELEPHONE,
        @EMP_MOBILEPHONE = EMP_MOBILEPHONE,
        @EMP_CITIZEN = EMP_CITIZEN,
        @EMP_CHECKLIST = EMP_CHECKLIST,
        @EMP_CLIENT = EMP_CLIENT,
        @NewSalaryStructure = NewSalaryStructure,
        @KDNVetting = KDNVetting,
        @SalaryStructure1000_3h = SalaryStructure1000_3h,
        @VisaExpiryDate = VisaExpiryDate,
        @PassportExpiryDate = PassportExpiryDate,
        @FOMEMA_MedicalCheckupDate = FOMEMA_MedicalCheckupDate,
        @FOMEMA_1stAppealDate = FOMEMA_1stAppealDate,
        @FOMEMA_2ndAppealDate = FOMEMA_2ndAppealDate,
        @FOMEMA_NCDMonitoringDate = FOMEMA_NCDMonitoringDate,
        @FOMEMA_ResultDate = FOMEMA_ResultDate,
        @LastUpdatedBy = LastUpdatedBy
    FROM Employee
    WHERE EMP_ID = @EMP_ID;

    -- Get EmploymentDetails snapshot
    DECLARE @EMPPAY_JOB_TITLE VARCHAR(100), @EMPPAY_CATEGORY VARCHAR(50);
    DECLARE @EMPPAY_DATE_JOINED DATETIME, @EMPPAY_DATE_CONFIRM DATETIME;
    DECLARE @EMPPAY_DATE_RESIGNED DATETIME, @EMPPAY_BASIC_RATE FLOAT;
    DECLARE @SALARYLAB DECIMAL(18,2), @ATTENDANCEALLOWANCE DECIMAL(18,2);
    DECLARE @SpecialAllowance DECIMAL(18,2), @AttendanceAllowanceWorkingDays DECIMAL(18,2);
    DECLARE @AttendanceAllowanceFollowCalendar VARCHAR(1);

    SELECT 
        @EMPPAY_JOB_TITLE = EMPPAY_JOB_TITLE,
        @EMPPAY_CATEGORY = EMPPAY_CATEGORY,
        @EMPPAY_DATE_JOINED = EMPPAY_DATE_JOINED,
        @EMPPAY_DATE_CONFIRM = EMPPAY_DATE_CONFIRM,
        @EMPPAY_DATE_RESIGNED = EMPPAY_DATE_RESIGNED,
        @EMPPAY_BASIC_RATE = EMPPAY_BASIC_RATE,
        @SALARYLAB = SALARYLAB,
        @ATTENDANCEALLOWANCE = ATTENDANCEALLOWANCE,
        @SpecialAllowance = SpecialAllowance,
        @AttendanceAllowanceWorkingDays = AttendanceAllowanceWorkingDays,
        @AttendanceAllowanceFollowCalendar = AttendanceAllowanceFollowCalendar
    FROM EmploymentDetails
    WHERE EMPPAY_CODE = @EMP_CODE;

    -- Get EmployeeSalaryDetails snapshot
    DECLARE @EMPFL_BANK VARCHAR(100), @EMPFL_BK_ACCNO VARCHAR(50);
    DECLARE @EMPFL_TAX_NO VARCHAR(50), @EMPFL_EPFNO VARCHAR(50), @EMPFL_EPF8Pa BIT;
    DECLARE @EMPFL_SOSCO_NO VARCHAR(50), @EPFDETECT BIT, @PAYMODE VARCHAR(20);
    DECLARE @SOCSODETECT BIT, @TMPGUARD BIT, @DETECTBYND55 BIT, @INCOMETAXDETECT BIT;

    SELECT 
        @EMPFL_BANK = EMPFL_BANK,
        @EMPFL_BK_ACCNO = EMPFL_BK_ACCNO,
        @EMPFL_TAX_NO = EMPFL_TAX_NO,
        @EMPFL_EPFNO = EMPFL_EPFNO,
        @EMPFL_EPF8Pa = EMPFL_EPF8Pa,
        @EMPFL_SOSCO_NO = EMPFL_SOSCO_NO,
        @EPFDETECT = EPFDETECT,
        @PAYMODE = PAYMODE,
        @SOCSODETECT = SOCSODETECT,
        @TMPGUARD = TMPGUARD,
        @DETECTBYND55 = DETECTBYND55,
        @INCOMETAXDETECT = INCOMETAXDETECT
    FROM EmployeeSalaryDetails
    WHERE EMPFL_CODE = @EMP_CODE;

    -- Insert new EmployeeHistory row
    INSERT INTO EmployeeHistory (
        EMP_ID, EMP_ROLE, EMP_CODE, EMP_NAME, 
        EMP_ADDRESS1, EMP_ADDRESS2, EMP_POST_CODE, EMP_TOWN, EMP_STATE,
        EMP_NATIONAL, EMP_PHONE, EMP_HGH_EDU, EM_WORK_EXP, EMP_DATE_OF_BIRTH,
        EMP_IC_OLD, EMP_IC_NEW, EMP_IC_COLOR, EMP_PASSPORT_NO, EMP_SEX, EMP_RACE,
        EMP_MARTIAL_STATUS, EMP_SPOUSE_NAME, EMP_SP_IC, EMP_NO_CHILD, EMP_SP_WORK,
        EMP_PER_NAME_CONTACT, EMP_CONTACT_ADDRESS1, EMP_CONTACT_ADDRESS2,
        EMP_CONTACT_POST_CODE, EMP_CONTACT_TOWN, EMP_CONTACT_STATE, EMP_CONTACT_TELEPHONE,
        EMP_BRANCH_CODE, OldBranch, TransferDate, HasTransfered,
        EMP_MOBILEPHONE, EMP_CITIZEN, EMP_CHECKLIST, EMP_CLIENT,
        NewSalaryStructure, KDNVetting, SalaryStructure1000_3h,
        VisaExpiryDate, PassportExpiryDate, FOMEMA_MedicalCheckupDate,
        FOMEMA_1stAppealDate, FOMEMA_2ndAppealDate, FOMEMA_NCDMonitoringDate, FOMEMA_ResultDate,
        EMPPAY_JOB_TITLE, EMPPAY_CATEGORY, EMPPAY_DATE_JOINED, EMPPAY_DATE_CONFIRM,
        EMPPAY_DATE_RESIGNED, EMPPAY_BASIC_RATE, SALARYLAB, ATTENDANCEALLOWANCE,
        NewStructureATTENDANCEALLOWANCE, SpecialAllowance, AttendanceAllowanceWorkingDays,
        AttendanceAllowanceFollowCalendar,
        EMPFL_BANK, EMPFL_BK_ACCNO, EMPFL_TAX_NO, EMPFL_EPFNO, EMPFL_EPF8Pa,
        EMPFL_SOSCO_NO, EPFDETECT, PAYMODE, SOCSODETECT, TMPGUARD, DETECTBYND55, INCOMETAXDETECT,
        LASTUPDATE, LastUpdatedBy,
        Emp_StartDate, Emp_EndDate
    )
    VALUES (
        @EMP_ID, @EMP_ROLE, @EMP_CODE, @EMP_NAME,
        @EMP_ADDRESS1, @EMP_ADDRESS2, @EMP_POST_CODE, @EMP_TOWN, @EMP_STATE,
        @EMP_NATIONAL, @EMP_PHONE, @EMP_HGH_EDU, @EM_WORK_EXP, @EMP_DATE_OF_BIRTH,
        @EMP_IC_OLD, @EMP_IC_NEW, @EMP_IC_COLOR, @EMP_PASSPORT_NO, @EMP_SEX, @EMP_RACE,
        @EMP_MARTIAL_STATUS, @EMP_SPOUSE_NAME, @EMP_SP_IC, @EMP_NO_CHILD, @EMP_SP_WORK,
        @EMP_PER_NAME_CONTACT, @EMP_CONTACT_ADDRESS1, @EMP_CONTACT_ADDRESS2,
        @EMP_CONTACT_POST_CODE, @EMP_CONTACT_TOWN, @EMP_CONTACT_STATE, @EMP_CONTACT_TELEPHONE,
        'FWG008-MUAR',  -- NEW BRANCH
        'FWG002-PCH',   -- OldBranch
        '2026-11-01',   -- TransferDate
        1,              -- HasTransfered = TRUE
        @EMP_MOBILEPHONE, @EMP_CITIZEN, @EMP_CHECKLIST, @EMP_CLIENT,
        @NewSalaryStructure, @KDNVetting, @SalaryStructure1000_3h,
        @VisaExpiryDate, @PassportExpiryDate, @FOMEMA_MedicalCheckupDate,
        @FOMEMA_1stAppealDate, @FOMEMA_2ndAppealDate, @FOMEMA_NCDMonitoringDate, @FOMEMA_ResultDate,
        @EMPPAY_JOB_TITLE, @EMPPAY_CATEGORY, @EMPPAY_DATE_JOINED, @EMPPAY_DATE_CONFIRM,
        @EMPPAY_DATE_RESIGNED, @EMPPAY_BASIC_RATE, @SALARYLAB, @ATTENDANCEALLOWANCE,
        0,  -- NewStructureATTENDANCEALLOWANCE
        @SpecialAllowance, @AttendanceAllowanceWorkingDays, @AttendanceAllowanceFollowCalendar,
        @EMPFL_BANK, @EMPFL_BK_ACCNO, @EMPFL_TAX_NO, @EMPFL_EPFNO, @EMPFL_EPF8Pa,
        @EMPFL_SOSCO_NO, @EPFDETECT, @PAYMODE, @SOCSODETECT, @TMPGUARD, @DETECTBYND55, @INCOMETAXDETECT,
        GETDATE(), 'admin',
        '2026-11-01',  -- Emp_StartDate (Nov 1 transfer effective date)
        NULL           -- Emp_EndDate (open — still active)
    );

    PRINT '✅ New EmployeeHistory row created for FWG008-MUAR (Nov 1, 2026).';
END

PRINT '';

-- ──────────────────────────────────────────────────────────────────────────────
-- STEP 4: Close & create EmployeeSalaryDetailHistory rows
-- ──────────────────────────────────────────────────────────────────────────────
PRINT 'STEP 4: Fixing EmployeeSalaryDetailHistory...';
PRINT '----------------------------------------------';

-- Close old row
UPDATE EmployeeSalaryDetailHistory
SET Emp_EndDate = '2026-10-31'
WHERE EMP_ID = @EMP_ID
  AND EMPFL_BRANCHCODE = 'FWG002-PCH'
  AND Emp_EndDate IS NULL;

IF @@ROWCOUNT > 0
    PRINT '✅ Previous EmployeeSalaryDetailHistory row closed.';
ELSE
    PRINT '⚠️  No open EmployeeSalaryDetailHistory row found for FWG002-PCH.';

-- Create new row (if not exists)
IF NOT EXISTS (
    SELECT 1 FROM EmployeeSalaryDetailHistory
    WHERE EMP_ID = @EMP_ID 
      AND EMPFL_BRANCHCODE = 'FWG008-MUAR'
      AND Emp_StartDate = '2026-11-01'
)
BEGIN
    INSERT INTO EmployeeSalaryDetailHistory (
        EMP_ID, EMPFL_CODE, EMPFL_BRANCHCODE, SplitSalaryPayment,
        EMPFL_BANK, EMPFL_BK_ACCNO, EMPFL_2ndBank, EMPFL_2ndBK_ACCNO,
        EMPFL_TAX_NO, EMPFL_EPFNO, EMPFL_EPF8Pa, EMPFL_SOSCO_NO, SKBBK,
        EPFDETECT, PAYMODE, PAYMODE2, SOCSODETECT, TMPGUARD, DETECTBYND55, INCOMETAXDETECT,
        EMP_SP_TEL_NO, LASTUPDATE, LastUpdatedBy, Emp_StartDate, Emp_EndDate
    )
    SELECT 
        @EMP_ID, EMPFL_CODE, 'FWG008-MUAR', SplitSalaryPayment,
        EMPFL_BANK, EMPFL_BK_ACCNO, EMPFL_2ndBank, EMPFL_2ndBK_ACCNO,
        EMPFL_TAX_NO, EMPFL_EPFNO, EMPFL_EPF8Pa, EMPFL_SOSCO_NO, SKBBK,
        EPFDETECT, PAYMODE, PAYMODE2, SOCSODETECT, TMPGUARD, DETECTBYND55, INCOMETAXDETECT,
        EMP_SP_TEL_NO, GETDATE(), 'admin', '2026-11-01', NULL
    FROM EmployeeSalaryDetails
    WHERE EMPFL_CODE = @EMP_CODE;

    PRINT '✅ New EmployeeSalaryDetailHistory row created for FWG008-MUAR.';
END
ELSE
    PRINT '⚠️  EmployeeSalaryDetailHistory row already exists for FWG008-MUAR.';

PRINT '';

-- ──────────────────────────────────────────────────────────────────────────────
-- STEP 5: Close & create EmploymentDetailsHistory rows
-- ──────────────────────────────────────────────────────────────────────────────
PRINT 'STEP 5: Fixing EmploymentDetailsHistory...';
PRINT '-------------------------------------------';

-- Close old row
UPDATE EmploymentDetailsHistory
SET Emp_EndDate = '2026-10-31'
WHERE EMP_ID = @EMP_ID
  AND EMPPAY_BRANCHCODE = 'FWG002-PCH'
  AND Emp_EndDate IS NULL;

IF @@ROWCOUNT > 0
    PRINT '✅ Previous EmploymentDetailsHistory row closed.';
ELSE
    PRINT '⚠️  No open EmploymentDetailsHistory row found for FWG002-PCH.';

-- Create new row (if not exists)
IF NOT EXISTS (
    SELECT 1 FROM EmploymentDetailsHistory
    WHERE EMP_ID = @EMP_ID 
      AND EMPPAY_BRANCHCODE = 'FWG008-MUAR'
      AND Emp_StartDate = '2026-11-01'
)
BEGIN
    INSERT INTO EmploymentDetailsHistory (
        EMP_ID, EMPPAY_CODE, EMPPAY_BRANCHCODE, EMPPAY_JOB_TITLE, EMPPAY_CATEGORY,
        EMPPAY_DATE_JOINED, EMPPAY_DATE_CONFIRM, EMPPAY_DATE_RESIGNED,
        EMPPAY_BASIC_RATE, SALARYLAB, ATTENDANCEALLOWANCE, NewStructureATTENDANCEALLOWANCE,
        SpecialAllowance, AttendanceAllowanceWorkingDays, AttendanceAllowanceFollowCalendar,
        KPI, LASTUPDATE, LastUpdatedBy, Emp_StartDate, Emp_EndDate
    )
    SELECT 
        @EMP_ID, EMPPAY_CODE, 'FWG008-MUAR', EMPPAY_JOB_TITLE, EMPPAY_CATEGORY,
        EMPPAY_DATE_JOINED, EMPPAY_DATE_CONFIRM, EMPPAY_DATE_RESIGNED,
        EMPPAY_BASIC_RATE, SALARYLAB, ATTENDANCEALLOWANCE, NewStructureATTENDANCEALLOWANCE,
        SpecialAllowance, AttendanceAllowanceWorkingDays, AttendanceAllowanceFollowCalendar,
        KPI, GETDATE(), 'admin', '2026-11-01', NULL
    FROM EmploymentDetails
    WHERE EMPPAY_CODE = @EMP_CODE;

    PRINT '✅ New EmploymentDetailsHistory row created for FWG008-MUAR.';
END
ELSE
    PRINT '⚠️  EmploymentDetailsHistory row already exists for FWG008-MUAR.';

PRINT '';

-- ──────────────────────────────────────────────────────────────────────────────
-- STEP 6: Verify final state (after fix)
-- ──────────────────────────────────────────────────────────────────────────────
PRINT '===============================================================================';
PRINT 'STEP 6: Final state (after fix) — VERIFY THIS!';
PRINT '===============================================================================';
PRINT '';

PRINT 'Employee table (should show OldBranch, TransferDate = Nov 1, HasTransfered = 1):';
PRINT '---------------------------------------------------------------------------------';
SELECT 
    EMP_ID, 
    EMP_CODE, 
    EMP_BRANCH_CODE, 
    OldBranch, 
    TransferDate, 
    HasTransfered 
FROM Employee 
WHERE EMP_CODE = 'FWGG000150';

PRINT '';
PRINT 'EmployeeHistory (should show 2 rows: FWG002-PCH closed Oct 31, FWG008-MUAR open Nov 1):';
PRINT '----------------------------------------------------------------------------------------';
SELECT 
    EMP_HISTORY_ID, 
    EMP_BRANCH_CODE, 
    Emp_StartDate, 
    Emp_EndDate
FROM EmployeeHistory 
WHERE EMP_ID = @EMP_ID
ORDER BY EMP_HISTORY_ID;

PRINT '';
PRINT 'EmployeeSalaryDetailHistory (should show 2 rows):';
PRINT '--------------------------------------------------';
SELECT 
    EMPFL_HISTORY_ID,
    EMPFL_BRANCHCODE,
    Emp_StartDate,
    Emp_EndDate
FROM EmployeeSalaryDetailHistory
WHERE EMP_ID = @EMP_ID
ORDER BY EMPFL_HISTORY_ID;

PRINT '';
PRINT 'EmploymentDetailsHistory (should show 2 rows):';
PRINT '-----------------------------------------------';
SELECT 
    EMPPAY_HISTORY_ID,
    EMPPAY_BRANCHCODE,
    Emp_StartDate,
    Emp_EndDate
FROM EmploymentDetailsHistory
WHERE EMP_ID = @EMP_ID
ORDER BY EMPPAY_HISTORY_ID;

PRINT '';
PRINT '===============================================================================';
PRINT '✅ FIX COMPLETE!';
PRINT '';
PRINT 'EXPECTED RESULTS:';
PRINT '  - Employee.OldBranch           = FWG002-PCH';
PRINT '  - Employee.TransferDate        = 2026-11-01';
PRINT '  - Employee.HasTransfered       = 1';
PRINT '  - EmployeeHistory              = 2 rows (old closed Oct 31, new open Nov 1)';
PRINT '  - EmployeeSalaryDetailHistory  = 2 rows';
PRINT '  - EmploymentDetailsHistory     = 2 rows';
PRINT '';
PRINT 'If everything looks correct above, the fix is successful!';
PRINT '===============================================================================';
GO
