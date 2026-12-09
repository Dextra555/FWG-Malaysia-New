# FARIDAH BINTI HASAN Duplicate Issue — Root Cause & Fix Guide

> **Issue:** NetPayReport (SalaryStatement.rpt) shows FARIDAH BINTI HASAN **two times** with same IC Number & Join Date.
> 
> **Report Path:** `UatReports-new/UatReports/Payroll/NetPayReport.aspx`  
> **Crystal Report:** `SalaryStatement.rpt`  
> **Period:** November 2026

---

## 1. Root Cause — எப்படி இந்த Issue வந்தது?

### A. **Payslip Table-ல Duplicate Entries** (Most Likely ✅)

Same employee-க்கு **same period-க்கு 2 payslip records** create ஆகியிருக்கலாம்:

```sql
PaySlipID | EmployeeID | EmployeeName           | IC_Number      | PeriodMonth | PeriodYear | NetPay
----------|------------|------------------------|----------------|-------------|------------|--------
12345     | 789        | FARIDAH BINTI HASAN    | 760702-02-5788 | 11          | 2026       | 2851.38
12399     | 789        | FARIDAH BINTI HASAN    | 760702-02-5788 | 11          | 2026       | 2851.38
```

**எப்படி Duplicate Create ஆச்சு?**
1. User accidentally **Submit button இரண்டு முறை click** பண்ணினாங்கள்
2. Payroll batch process **twice run** ஆச்சு (cron job / manual)
3. API endpoint-ல **duplicate prevention check இல்லை** (no UNIQUE constraint)

---

### B. **Crystal Report JOIN Logic Issue** (Less Likely)

`SalaryStatement.rpt`-ல Employee ↔ Payslip JOIN தவறாக இருந்தால்:
- Cartesian product வரும் (1 employee × 2 payslips = 2 rows)
- Report-ல **grouping** இல்லன்னா duplicate காட்டும்

---

## 2. Live Server-ல எப்படி Check பண்றது? (Step-by-Step)

### Step 1: SQL Server-ல Connect பண்ணு

```
Server: 124.217.236.37\SQLEXPRESS  (or .\SQLEXPRESS if local)
Database: FWGServerDB  (Live) or OBMSUATNEW (UAT)
Login: sa / obmsuser
```

### Step 2: Run CHECK Script

```bash
# SQL file நாம create பண்ணினோம்:
d:\FWG-Malasiya\CHECK_DUPLICATE_PAYSLIP.sql
```

**SSMS-ல open பண்ணி F5 press பண்ணு.**

---

### Step 3: Results Interpret பண்ணு

| Query Result                          | Meaning                                              |
|---------------------------------------|------------------------------------------------------|
| **Step 1 returns 1 row**             | ✅ Employee table-ல FARIDAH correctly exists         |
| **Step 2 returns 2 rows**            | ❌ **DUPLICATE PAYSLIPS FOUND!** இதுதான் issue       |
| **Step 3 returns FARIDAH (count=2)** | ❌ Confirms duplicate payslips for Nov 2026          |
| **Step 4 returns 1 row**             | ✅ Salary details correct (no issue here)            |
| **Step 5 returns 1 row**             | ✅ Employment details correct (no issue here)        |

**Expected output if duplicate found:**

```
EmployeeID | EmployeeName           | IC_Number      | PeriodMonth | PeriodYear | DuplicateCount
-----------|------------------------|----------------|-------------|------------|---------------
789        | FARIDAH BINTI HASAN    | 760702-02-5788 | 11          | 2026       | 2
```

---

## 3. எப்படி Fix பண்றது? (Solution)

### Option A: DELETE Duplicate Payslip (RECOMMENDED ✅)

```bash
# SQL file:
d:\FWG-Malasiya\FIX_DUPLICATE_PAYSLIP.sql
```

**⚠️ முக்கியமான Steps:**

```sql
-- 1. Preview which records will be deleted (run this first)
SELECT * FROM Payslip WHERE ...  -- (Step 2 in FIX script)

-- 2. ✅ BACKUP எடு!
BACKUP DATABASE FWGServerDB TO DISK = 'C:\Backup\FWGServerDB_Before_PayslipFix.bak';

-- 3. DELETE duplicate (run Step 3 in FIX script)
-- Keep latest PaySlipID, delete older duplicates

-- 4. Verify deletion succeeded
SELECT ... GROUP BY ... HAVING COUNT(*) > 1;  -- Should return 0 rows
```

---

### Option B: Manual Delete (Specific Employee Only)

```sql
-- Safer if you want to fix FARIDAH only:
DELETE FROM Payslip
WHERE PaySlipID = 12345;  -- ← older PaySlipID (replace with actual)

-- Keep the latest PaySlipID (e.g., 12399)
```

**எந்த PaySlipID delete பண்றது?**
- **CreatedDate** பார் — older date-ஐ delete பண்ணு
- **PaySlipID** பார் — lower ID-ஐ delete பண்ணு
- **ModifiedDate** பார் — recent modified-ஐ **keep** பண்ணு

---

## 4. Future-ல இந்த Issue வராம இருக்க — Prevention

### A. **Database UNIQUE Constraint Add பண்ணு**

```sql
-- Migration script create பண்ணு:
-- Database/XX.PayslipDuplicatePrevention_Migration.sql

ALTER TABLE Payslip
ADD CONSTRAINT UQ_Payslip_Employee_Period 
UNIQUE (EmployeeID, PeriodMonth, PeriodYear);
```

இது same employee-க்கு same period-ல **second insert-ஐ block** பண்ணும்.

---

### B. **API Endpoint-ல Check Add பண்ணு**

```csharp
// OBMS.WebAPI/Repositories/PayrollRepository.cs

public async Task<int> SavePayslip(PayslipDto payslip)
{
    // ⚠️ Check if payslip already exists
    var existingPayslip = await _context.Payslips
        .FirstOrDefaultAsync(p => 
            p.EmployeeID == payslip.EmployeeID &&
            p.PeriodMonth == payslip.PeriodMonth &&
            p.PeriodYear == payslip.PeriodYear);

    if (existingPayslip != null)
    {
        // Update existing instead of creating duplicate
        existingPayslip.NetPay = payslip.NetPay;
        existingPayslip.BasicSalary = payslip.BasicSalary;
        existingPayslip.ModifiedDate = DateTime.Now;
        return existingPayslip.PaySlipID;
    }

    // Create new payslip
    var newPayslip = new Payslip { ... };
    _context.Payslips.Add(newPayslip);
    await _context.SaveChangesAsync();
    return newPayslip.PaySlipID;
}
```

---

### C. **Angular UI-ல Submit Button Disable பண்ணு**

```typescript
// OBMSAPP-UI/angularapp/src/app/modules/payroll/generate-payslip/...

onSubmit(): void {
  // Prevent double-click
  this.isSubmitting = true;
  
  this.payrollService.generatePayslip(this.form.value).subscribe({
    next: (res) => {
      this.toastr.success('Payslip generated successfully');
      this.isSubmitting = false;
    },
    error: (err) => {
      this.toastr.error('Failed to generate payslip');
      this.isSubmitting = false;
    }
  });
}
```

```html
<button type="submit" [disabled]="isSubmitting || form.invalid">
  {{ isSubmitting ? 'Processing...' : 'Generate Payslip' }}
</button>
```

---

## 5. Live Server-ல எப்படி Run பண்றது? (Deployment Steps)

### Step 1: Backup எடு (CRITICAL ⚠️)

```sql
-- SSMS-ல run பண்ணு:
BACKUP DATABASE FWGServerDB 
TO DISK = 'C:\Backup\FWGServerDB_20260112_Before_PayslipFix.bak'
WITH FORMAT, INIT, NAME = 'Before Payslip Duplicate Fix';
```

### Step 2: Check Script Run பண்ணு

```
d:\FWG-Malasiya\CHECK_DUPLICATE_PAYSLIP.sql
→ SSMS-ல open பண்ணி F5 press
→ Results-ல duplicate இருக்கா confirm பண்ணு
```

### Step 3: Fix Script Run பண்ணு

```
d:\FWG-Malasiya\FIX_DUPLICATE_PAYSLIP.sql
→ Step 2 (Preview) run பண்ணு first
→ Confirm பண்ணி Step 3 (DELETE) uncomment பண்ணி run பண்ணு
```

### Step 4: Verify Deletion

```sql
-- Should return 0 rows:
SELECT 
    ps.EmployeeID,
    e.EmployeeName,
    COUNT(*) AS PayslipCount
FROM Payslip ps
INNER JOIN Employee e ON e.EmployeeID = ps.EmployeeID
WHERE ps.PeriodMonth = 11
  AND ps.PeriodYear = 2026
GROUP BY ps.EmployeeID, e.EmployeeName
HAVING COUNT(*) > 1;
```

### Step 5: Test Report

```
1. Browser-ல report open பண்ணு:
   http://124.217.236.37:8008/Payroll/NetPayReport.aspx?Branch=...&Period=2026-11-01&...

2. FARIDAH BINTI HASAN one time மட்டும் வருதா check பண்ணு

3. ✅ Fixed!
```

---

## 6. Quick Reference Commands

```powershell
# 1. Check duplicate in Live DB
sqlcmd -S 124.217.236.37\SQLEXPRESS -d FWGServerDB -U sa -P server@123 -i "d:\FWG-Malasiya\CHECK_DUPLICATE_PAYSLIP.sql"

# 2. Backup before fix
sqlcmd -S 124.217.236.37\SQLEXPRESS -d FWGServerDB -U sa -P server@123 -Q "BACKUP DATABASE FWGServerDB TO DISK='C:\Backup\FWGServerDB_PayslipFix.bak'"

# 3. Run fix script
sqlcmd -S 124.217.236.37\SQLEXPRESS -d FWGServerDB -U sa -P server@123 -i "d:\FWG-Malasiya\FIX_DUPLICATE_PAYSLIP.sql"
```

---

## 7. Files Created இந்த Fix-க்காக

```
d:\FWG-Malasiya\
├── CHECK_DUPLICATE_PAYSLIP.sql      ← Step 1: Issue identify பண்ண
├── FIX_DUPLICATE_PAYSLIP.sql        ← Step 2: Duplicate delete பண்ண
└── FARIDAH_DUPLICATE_ISSUE_GUIDE.md ← Full guide (this file)
```

---

## 8. Summary — எப்படி சரி பண்ணுவது

| Step | Action                                | File/Command                             |
|------|---------------------------------------|------------------------------------------|
| 1    | Live DB-ல duplicate check பண்ணு      | `CHECK_DUPLICATE_PAYSLIP.sql`            |
| 2    | Backup எடு                            | `BACKUP DATABASE FWGServerDB ...`        |
| 3    | Duplicate payslip delete பண்ணு       | `FIX_DUPLICATE_PAYSLIP.sql` (Step 3)     |
| 4    | Verify deletion                       | `FIX_DUPLICATE_PAYSLIP.sql` (Step 4)     |
| 5    | Test report browser-ல                 | NetPayReport.aspx open பண்ணு             |
| 6    | Future prevention (optional)          | Database UNIQUE constraint add பண்ணு     |

---

## 9. Contact & Support

**Issue:** FARIDAH BINTI HASAN duplicate in NetPayReport  
**Report:** `Payroll/NetPayReport.aspx` (SalaryStatement.rpt)  
**Root Cause:** Duplicate Payslip table entries for Nov 2026  
**Fix:** Delete duplicate payslip, keep latest PaySlipID  
**Prevention:** Add UNIQUE constraint on `(EmployeeID, PeriodMonth, PeriodYear)`  

---

**✅ Ready to run?**
1. Backup எடு
2. CHECK script run பண்ணு
3. FIX script run பண்ணு
4. Test பண்ணு

Good luck! 🚀
