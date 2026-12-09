-- ═══════════════════════════════════════════════════════════════════════════
-- Migration 69 : sp_InventoryDashboard RS9 — Add Puspakom & SPAD expiry alerts
-- Purpose      :
--   Update RS9 (Asset Expiry Alerts) in sp_InventoryDashboard to include:
--     - Puspakom Inspection Date (PuspakomInspectionDate)
--     - SPAD License Renewal Date (SPADLicenseRenewalDate)
--   alongside existing Road Tax, Insurance, Service alerts.
--
-- IDEMPOTENT: DROP + CREATE full SP. Safe to re-run.
-- Target DB  : OBMSUATNEW
-- ═══════════════════════════════════════════════════════════════════════════
PRINT 'Migration 69: Updating sp_InventoryDashboard RS9 with Puspakom & SPAD alerts...';

IF OBJECT_ID('dbo.sp_InventoryDashboard', 'P') IS NOT NULL
BEGIN
    DROP PROCEDURE dbo.sp_InventoryDashboard;
    PRINT 'sp_InventoryDashboard: dropped.';
END
GO

CREATE PROCEDURE dbo.sp_InventoryDashboard
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @MonthStart DATE = DATEADD(DAY, 1 - DAY(GETDATE()), CAST(GETDATE() AS DATE));
    DECLARE @MonthEnd   DATE = CAST(GETDATE() AS DATE);

    -- ── Reusable CTEs ──────────────────────────────────────────────────────
    -- Current balance per (WarehouseID, ItemID)
    ;WITH CurrentBalance AS (
        SELECT
            sl.WarehouseID,
            sl.ItemID,
            SUM(sl.InQty - sl.OutQty) AS BalanceQty
        FROM StockLedger sl
        GROUP BY sl.WarehouseID, sl.ItemID
    ),
    -- Last non-zero unit cost per (WarehouseID, ItemID)
    LastCost AS (
        SELECT
            sl.WarehouseID,
            sl.ItemID,
            sl.UnitCost,
            ROW_NUMBER() OVER (
                PARTITION BY sl.WarehouseID, sl.ItemID
                ORDER BY sl.TransactionDate DESC, sl.ID DESC
            ) AS rn
        FROM StockLedger sl
        WHERE ISNULL(sl.UnitCost, 0) > 0
    )

    -- ══════════════════════════════════════════════════════════════════════
    -- RS1 : KPI Cards (single row)
    -- ══════════════════════════════════════════════════════════════════════
    SELECT
        (SELECT COUNT(*) FROM ItemMaster)
            AS TotalItems,
        ISNULL((
            SELECT SUM(cb.BalanceQty * ISNULL(lc.UnitCost, 0))
            FROM CurrentBalance cb
            LEFT JOIN LastCost lc
                ON lc.WarehouseID = cb.WarehouseID
               AND lc.ItemID      = cb.ItemID
               AND lc.rn          = 1
            WHERE cb.BalanceQty > 0
        ), 0) AS TotalStockValue,
        ISNULL((
            SELECT SUM(BalanceQty)
            FROM CurrentBalance
            WHERE BalanceQty > 0
        ), 0) AS TotalStockQty,
        (
            SELECT COUNT(*)
            FROM StockTransfer
            WHERE IsActive = 1
              AND TransferDate >= @MonthStart
              AND TransferDate <= @MonthEnd
        ) AS PendingTransfers,
        (
            SELECT
                (SELECT COUNT(*) FROM PurchaseRequisition  WHERE IsActive=1 AND Status='Submitted') +
                (SELECT COUNT(*) FROM PurchaseOrder        WHERE IsActive=1 AND Status='Submitted') +
                (SELECT COUNT(*) FROM StockAdjustment      WHERE IsActive=1 AND Status='Submitted') +
                (SELECT COUNT(*) FROM StockRequest         WHERE IsActive=1 AND Status='Submitted')
        ) AS PendingIssues,
        (
            SELECT COUNT(DISTINCT cb.ItemID)
            FROM CurrentBalance cb
            INNER JOIN ItemMaster im ON im.ID = cb.ItemID
            WHERE ISNULL(im.ReorderLevel, 0) > 0
              AND cb.BalanceQty <= im.ReorderLevel
        ) AS LowStockItems;

    -- ══════════════════════════════════════════════════════════════════════
    -- RS2 : Warehouse Stock Value (donut chart)
    -- ══════════════════════════════════════════════════════════════════════
    ;WITH CurrentBalance2 AS (
        SELECT sl.WarehouseID, sl.ItemID,
               SUM(sl.InQty - sl.OutQty) AS BalanceQty
        FROM StockLedger sl
        GROUP BY sl.WarehouseID, sl.ItemID
    ),
    LastCost2 AS (
        SELECT sl.WarehouseID, sl.ItemID, sl.UnitCost,
               ROW_NUMBER() OVER (
                   PARTITION BY sl.WarehouseID, sl.ItemID
                   ORDER BY sl.TransactionDate DESC, sl.ID DESC
               ) AS rn
        FROM StockLedger sl
        WHERE ISNULL(sl.UnitCost, 0) > 0
    )
    SELECT
        wh.ID                                                               AS WarehouseID,
        wh.Name                                                             AS WarehouseName,
        ISNULL(SUM(CASE WHEN cb.BalanceQty > 0
                        THEN cb.BalanceQty * ISNULL(lc.UnitCost, 0)
                        ELSE 0 END), 0)                                     AS StockValue,
        ISNULL(SUM(CASE WHEN cb.BalanceQty > 0 THEN cb.BalanceQty ELSE 0 END), 0) AS StockQty
    FROM WarehouseMaster wh
    INNER JOIN CurrentBalance2 cb ON cb.WarehouseID = wh.ID
    LEFT  JOIN LastCost2 lc
           ON lc.WarehouseID = cb.WarehouseID
          AND lc.ItemID      = cb.ItemID
          AND lc.rn          = 1
    WHERE wh.IsActive = 1
    GROUP BY wh.ID, wh.Name
    HAVING ISNULL(SUM(CASE WHEN cb.BalanceQty > 0 THEN cb.BalanceQty ELSE 0 END), 0) > 0
    ORDER BY StockValue DESC;

    -- ══════════════════════════════════════════════════════════════════════
    -- RS3 : Monthly Inward vs Outward by day (bar chart)
    -- ══════════════════════════════════════════════════════════════════════
    ;WITH CalendarDays AS (
        SELECT @MonthStart AS CalDate
        UNION ALL
        SELECT DATEADD(DAY, 1, CalDate)
        FROM CalendarDays
        WHERE DATEADD(DAY, 1, CalDate) <= @MonthEnd
    ),
    DailyMov AS (
        SELECT
            CAST(sl.TransactionDate AS DATE) AS TxDate,
            SUM(sl.InQty)                    AS TotalIn,
            SUM(sl.OutQty)                   AS TotalOut
        FROM StockLedger sl
        WHERE CAST(sl.TransactionDate AS DATE) >= @MonthStart
          AND CAST(sl.TransactionDate AS DATE) <= @MonthEnd
        GROUP BY CAST(sl.TransactionDate AS DATE)
    ),
    Bucketed AS (
        SELECT
            ((DAY(cd.CalDate) - 1) / 5) * 5 + 1                         AS BucketStart,
            CASE WHEN ((DAY(cd.CalDate) - 1) / 5) * 5 + 5 >
                      DAY(EOMONTH(CAST(@MonthStart AS DATE)))
                 THEN DAY(EOMONTH(CAST(@MonthStart AS DATE)))
                 ELSE ((DAY(cd.CalDate) - 1) / 5) * 5 + 5
            END                                                          AS BucketEnd,
            ISNULL(dm.TotalIn,  0)                                       AS InQty,
            ISNULL(dm.TotalOut, 0)                                       AS OutQty
        FROM CalendarDays cd
        LEFT JOIN DailyMov dm ON dm.TxDate = cd.CalDate
    )
    SELECT
        CAST(BucketStart AS NVARCHAR(2)) + '-' +
        CAST(BucketEnd   AS NVARCHAR(2))         AS DateLabel,
        SUM(InQty)                               AS InwardQty,
        SUM(OutQty)                              AS OutwardQty
    FROM Bucketed
    GROUP BY BucketStart, BucketEnd
    ORDER BY BucketStart
    OPTION (MAXRECURSION 31);

    -- ══════════════════════════════════════════════════════════════════════
    -- RS4 : Warehouse Stock Summary (right-side panel)
    -- ══════════════════════════════════════════════════════════════════════
    ;WITH WhsLedger AS (
        SELECT
            SUM(CASE WHEN sl.TransactionType = 'OPENING'
                     THEN sl.InQty ELSE 0 END)  AS OpeningQty,
            SUM(CASE WHEN sl.TransactionType <> 'OPENING'
                     THEN sl.InQty ELSE 0 END)  AS InwardQty,
            SUM(sl.OutQty)                      AS OutwardQty,
            SUM(sl.InQty - sl.OutQty)           AS ClosingQty
        FROM StockLedger sl
    ),
    WhsValue AS (
        SELECT ISNULL(SUM(sub.BalanceQty * ISNULL(sub.LastCost, 0)), 0) AS TotalValue
        FROM (
            SELECT sl.WarehouseID, sl.ItemID,
                   SUM(sl.InQty - sl.OutQty) AS BalanceQty,
                   MAX(CASE WHEN ISNULL(sl.UnitCost,0) > 0 THEN sl.UnitCost END) AS LastCost
            FROM StockLedger sl
            GROUP BY sl.WarehouseID, sl.ItemID
        ) sub
        WHERE sub.BalanceQty > 0
    )
    SELECT
        ISNULL(wl.OpeningQty,  0)  AS OpeningQty,
        ISNULL(wl.InwardQty,   0)  AS InwardQty,
        ISNULL(wl.OutwardQty,  0)  AS OutwardQty,
        ISNULL(wl.ClosingQty,  0)  AS ClosingQty,
        ISNULL(wv.TotalValue,  0)  AS StockValue
    FROM WhsLedger wl
    CROSS JOIN WhsValue wv;

    -- ══════════════════════════════════════════════════════════════════════
    -- RS5 : Low Stock Alert
    -- ══════════════════════════════════════════════════════════════════════
    ;WITH CurrentBalance5 AS (
        SELECT sl.WarehouseID, sl.ItemID,
               SUM(sl.InQty - sl.OutQty) AS BalanceQty
        FROM StockLedger sl
        GROUP BY sl.WarehouseID, sl.ItemID
    )
    SELECT TOP 20
        im.Code                                 AS ItemCode,
        im.Name                                 AS ItemName,
        wh.Name                                 AS WarehouseName,
        ISNULL(cb.BalanceQty, 0)                AS AvailableQty,
        im.ReorderLevel                         AS ReorderLevel,
        'Low'                                   AS [Status]
    FROM CurrentBalance5 cb
    INNER JOIN ItemMaster im      ON im.ID  = cb.ItemID
    INNER JOIN WarehouseMaster wh ON wh.ID  = cb.WarehouseID
    WHERE ISNULL(im.ReorderLevel, 0) > 0
      AND cb.BalanceQty <= im.ReorderLevel
    ORDER BY (cb.BalanceQty / im.ReorderLevel) ASC,
             cb.BalanceQty ASC;

    -- ══════════════════════════════════════════════════════════════════════
    -- RS6 : Pending Activities (single row of counts)
    -- ══════════════════════════════════════════════════════════════════════
    SELECT
        (
            SELECT COUNT(*)
            FROM PurchaseRequisition pr
            WHERE pr.IsActive = 1
              AND pr.Status = 'Approved'
              AND NOT EXISTS (
                  SELECT 1 FROM PurchaseOrder po
                  WHERE po.PRID = pr.ID AND po.IsActive = 1
              )
        ) AS POsPending,
        (
            SELECT COUNT(*)
            FROM PurchaseOrder po
            WHERE po.IsActive = 1
              AND po.Status = 'Approved'
              AND NOT EXISTS (
                  SELECT 1 FROM GoodsReceiptNote grn
                  WHERE grn.POID = po.ID AND grn.IsActive = 1
              )
        ) AS GRNsPending,
        (
            SELECT COUNT(*)
            FROM StockRequest sr
            WHERE sr.IsActive = 1
              AND sr.Status = 'Approved'
              AND (sr.LinkedTransferID IS NULL OR sr.LinkedTransferID = 0)
        ) AS TransfersPending,
        (SELECT COUNT(*) FROM StockIssueDoc
         WHERE IsActive = 1
           AND IssueDate >= @MonthStart
           AND IssueDate <= @MonthEnd) AS IssuesPending,
        (SELECT COUNT(*) FROM StockAdjustment
         WHERE IsActive = 1
           AND Status IN ('Draft', 'Submitted')) AS AdjustmentsPending,
        (
            (SELECT COUNT(*) FROM PurchaseRequisition WHERE IsActive = 1 AND Status = 'Submitted') +
            (SELECT COUNT(*) FROM PurchaseOrder       WHERE IsActive = 1 AND Status = 'Submitted') +
            (SELECT COUNT(*) FROM StockRequest        WHERE IsActive = 1 AND Status = 'Submitted') +
            (SELECT COUNT(*) FROM StockAdjustment     WHERE IsActive = 1 AND Status = 'Submitted') +
            (SELECT COUNT(*) FROM AssetDisposal       WHERE IsActive = 1 AND Status = 'Submitted')
        ) AS ApprovalsPending;

    -- ══════════════════════════════════════════════════════════════════════
    -- RS7 : Recent Stock Transactions (last 20)
    -- ══════════════════════════════════════════════════════════════════════
    SELECT TOP 20
        CAST(sl.TransactionDate AS DATE)        AS TxDate,
        CASE sl.TransactionType
            WHEN 'OPENING'      THEN 'Opening Stock'
            WHEN 'STOCK_IN'     THEN 'GRN (In)'
            WHEN 'ISSUE'        THEN 'Issue (Out)'
            WHEN 'ISSUE_RETURN' THEN 'Issue Return'
            WHEN 'TRANSFER_IN'  THEN 'Transfer In'
            WHEN 'TRANSFER_OUT' THEN 'Transfer Out'
            WHEN 'ADJ_PLUS'     THEN 'Adjustment (In)'
            WHEN 'ADJ_MINUS'    THEN 'Adjustment (Out)'
            WHEN 'PURCHASE_RTN' THEN 'Purchase Return'
            WHEN 'DAMAGE_LOSS'  THEN 'Damage / Loss'
            ELSE sl.TransactionType
        END                                     AS TxType,
        sl.ReferenceNo                          AS RefNo,
        im.Name                                 AS ItemName,
        wh.Name                                 AS WarehouseName,
        CASE WHEN sl.InQty > 0 THEN sl.InQty ELSE sl.OutQty END AS Qty,
        sl.TransactionType                      AS TxTypeCode
    FROM StockLedger sl
    INNER JOIN ItemMaster     im ON im.ID = sl.ItemID
    INNER JOIN WarehouseMaster wh ON wh.ID = sl.WarehouseID
    ORDER BY sl.TransactionDate DESC, sl.ID DESC;

    -- ══════════════════════════════════════════════════════════════════════
    -- RS8 : Stock Quantity by Warehouse — Top 5 Items
    -- ══════════════════════════════════════════════════════════════════════
    ;WITH ItemWHBalance AS (
        SELECT sl.ItemID, sl.WarehouseID,
               SUM(sl.InQty - sl.OutQty) AS BalanceQty
        FROM StockLedger sl
        GROUP BY sl.ItemID, sl.WarehouseID
    ),
    ItemTotal AS (
        SELECT ItemID,
               SUM(CASE WHEN BalanceQty > 0 THEN BalanceQty ELSE 0 END) AS TotalQty
        FROM ItemWHBalance
        GROUP BY ItemID
    ),
    Top5Items AS (
        SELECT TOP 5 ItemID, TotalQty
        FROM ItemTotal
        WHERE TotalQty > 0
        ORDER BY TotalQty DESC
    )
    SELECT
        im.Name                                                     AS ItemName,
        wh.Name                                                     AS WarehouseName,
        CASE WHEN iwb.BalanceQty > 0 THEN iwb.BalanceQty ELSE 0 END AS Qty,
        t5.TotalQty
    FROM Top5Items t5
    INNER JOIN ItemMaster      im  ON im.ID  = t5.ItemID
    INNER JOIN ItemWHBalance   iwb ON iwb.ItemID = t5.ItemID
    INNER JOIN WarehouseMaster wh  ON wh.ID  = iwb.WarehouseID
    WHERE iwb.BalanceQty > 0
    ORDER BY t5.TotalQty DESC, wh.Name;

    -- ══════════════════════════════════════════════════════════════════════
    -- RS9 : Asset Expiry Alerts (next 30 days)
    --   ExpiryType values:
    --     'Road Tax'    — RoadTaxRenewalDate
    --     'Insurance'   — InsuranceRenewalDate
    --     'Puspakom'    — PuspakomInspectionDate
    --     'SPAD License'— SPADLicenseRenewalDate
    --     'Service'     — ServiceLastDate + 3 months (next due)
    --   One row per asset per expiry type.
    -- ══════════════════════════════════════════════════════════════════════
    SELECT
        am.ID                                                           AS AssetID,
        am.AssetCode                                                    AS AssetCode,
        am.Name                                                         AS AssetName,
        ISNULL(am.SerialNumber, '')                                     AS SerialNumber,
        exp.ExpiryType                                                  AS ExpiryType,
        exp.ExpiryDate                                                  AS ExpiryDate,
        DATEDIFF(DAY, CAST(GETDATE() AS DATE),
                      CAST(exp.ExpiryDate AS DATE))                     AS DaysLeft
    FROM AssetMaster am
    CROSS APPLY (
        VALUES
            ('Road Tax',     am.RoadTaxRenewalDate),
            ('Insurance',    am.InsuranceRenewalDate),
            ('Puspakom',     am.PuspakomInspectionDate),
            ('SPAD License', am.SPADLicenseRenewalDate),
            ('Service',      DATEADD(MONTH, 3, am.ServiceLastDate))
    ) AS exp(ExpiryType, ExpiryDate)
    WHERE am.IsActive = 1
      AND exp.ExpiryDate IS NOT NULL
      AND CAST(exp.ExpiryDate AS DATE) <= CAST(DATEADD(DAY, 30, GETDATE()) AS DATE)
    ORDER BY exp.ExpiryDate ASC, am.Name ASC;

END
GO

PRINT '============================================================';
PRINT 'Migration 69 - sp_InventoryDashboard RS9 Puspakom+SPAD - Done.';
PRINT '============================================================';
GO

-- VERIFY:
-- EXEC sp_InventoryDashboard;
