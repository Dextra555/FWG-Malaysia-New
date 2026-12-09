-- ============================================================
-- Migration 72 — sp_Report_PO : SupplierAddress split into
--                Address1 and Address2 separate columns
-- IDEMPOTENT — safe to re-run
-- ============================================================

SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('sp_Report_PO', 'P') IS NOT NULL
    DROP PROCEDURE sp_Report_PO;
GO

CREATE PROCEDURE sp_Report_PO
    @POID INT
AS
BEGIN
    SET NOCOUNT ON;

    -- ── Header ──────────────────────────────────────────────────────────────
    SELECT
        po.ID,
        po.PONumber,
        CONVERT(VARCHAR(20), po.PODate,       106) AS PODate,
        CONVERT(VARCHAR(20), po.ExpectedDate, 106) AS ExpectedDate,
        po.Status,
        ISNULL(po.Remarks, '')              AS Remarks,
        ISNULL(po.TotalAmount, 0)           AS TotalAmount,
        s.Name                              AS SupplierName,
        ISNULL(s.Address1, '')              AS SupplierAddress1,
        ISNULL(s.Address2, '')              AS SupplierAddress2,
        ISNULL(s.Phone, '')                 AS SupplierPhone,
        wm.Name                             AS WarehouseName,
        ISNULL(pr.PRNumber, '')             AS LinkedPRNumber,
        po.PRID,
        ISNULL(po.LastUpdatedBy, '')        AS RequestedBy,
        ISNULL(po.SubmittedBy, po.LastUpdatedBy) AS SubmittedBy,
        ISNULL(po.ApprovedBy, '')           AS ApprovedBy,
        CONVERT(VARCHAR(20), po.ApprovedDate, 106) AS ApprovedDate,
        ISNULL(po.RejectReason, '')         AS RejectReason
    FROM PurchaseOrder po
    INNER JOIN Suppliers          s  ON s.Id  = po.SupplierID
    INNER JOIN WarehouseMaster    wm ON wm.ID = po.WarehouseID
    LEFT  JOIN PurchaseRequisition pr ON pr.ID = po.PRID
    WHERE po.ID = @POID
      AND po.IsActive = 1;

    -- ── Detail lines ─────────────────────────────────────────────────────────
    SELECT
        d.ID,
        d.POID,
        im.Code                         AS ItemCode,
        im.Name                         AS ItemName,
        ISNULL(ic.Name, '')             AS CategoryName,
        ISNULL(um.Name, '')             AS UOMName,
        d.OrderedQty,
        ISNULL(d.ReceivedQty, 0)        AS ReceivedQty,
        (d.OrderedQty - ISNULL(d.ReceivedQty, 0)) AS PendingQty,
        d.UnitPrice,
        d.TotalPrice                    AS LineTotal,
        ISNULL(d.Remarks, '')           AS Remarks
    FROM PurchaseOrderDetail d
    INNER JOIN ItemMaster          im ON im.ID = d.ItemID
    LEFT  JOIN InventoryCategory   ic ON ic.ID = im.CategoryID
    LEFT  JOIN UOMMaster           um ON um.ID = d.UOMID
    WHERE d.POID = @POID
    ORDER BY d.ID;
END
GO

PRINT 'Migration 72 — sp_Report_PO updated: SupplierAddress1 + SupplierAddress2 separate columns.';
-- ============================================================
-- Migration 72 — sp_Report_PO : SupplierAddress split into
--                Address1 and Address2 separate columns
-- IDEMPOTENT — safe to re-run
-- ============================================================

SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID('sp_Report_PO', 'P') IS NOT NULL
    DROP PROCEDURE sp_Report_PO;
GO

CREATE PROCEDURE sp_Report_PO
    @POID INT
AS
BEGIN
    SET NOCOUNT ON;

    -- ── Header ──────────────────────────────────────────────────────────────
    SELECT
        po.ID,
        po.PONumber,
        CONVERT(VARCHAR(20), po.PODate,       106) AS PODate,
        CONVERT(VARCHAR(20), po.ExpectedDate, 106) AS ExpectedDate,
        po.Status,
        ISNULL(po.Remarks, '')              AS Remarks,
        ISNULL(po.TotalAmount, 0)           AS TotalAmount,
        s.Name                              AS SupplierName,
        ISNULL(s.Address1, '')              AS SupplierAddress1,
        ISNULL(s.Address2, '')              AS SupplierAddress2,
        ISNULL(s.Phone, '')                 AS SupplierPhone,
        wm.Name                             AS WarehouseName,
        ISNULL(pr.PRNumber, '')             AS LinkedPRNumber,
        po.PRID,
        ISNULL(po.LastUpdatedBy, '')        AS RequestedBy,
        ISNULL(po.SubmittedBy, po.LastUpdatedBy) AS SubmittedBy,
        ISNULL(po.ApprovedBy, '')           AS ApprovedBy,
        CONVERT(VARCHAR(20), po.ApprovedDate, 106) AS ApprovedDate,
        ISNULL(po.RejectReason, '')         AS RejectReason
    FROM PurchaseOrder po
    INNER JOIN Suppliers          s  ON s.Id  = po.SupplierID
    INNER JOIN WarehouseMaster    wm ON wm.ID = po.WarehouseID
    LEFT  JOIN PurchaseRequisition pr ON pr.ID = po.PRID
    WHERE po.ID = @POID
      AND po.IsActive = 1;

    -- ── Detail lines ─────────────────────────────────────────────────────────
    SELECT
        d.ID,
        d.POID,
        im.Code                         AS ItemCode,
        im.Name                         AS ItemName,
        ISNULL(ic.Name, '')             AS CategoryName,
        ISNULL(um.Name, '')             AS UOMName,
        d.OrderedQty,
        ISNULL(d.ReceivedQty, 0)        AS ReceivedQty,
        (d.OrderedQty - ISNULL(d.ReceivedQty, 0)) AS PendingQty,
        d.UnitPrice,
        d.TotalPrice                    AS LineTotal,
        ISNULL(d.Remarks, '')           AS Remarks
    FROM PurchaseOrderDetail d
    INNER JOIN ItemMaster          im ON im.ID = d.ItemID
    LEFT  JOIN InventoryCategory   ic ON ic.ID = im.CategoryID
    LEFT  JOIN UOMMaster           um ON um.ID = d.UOMID
    WHERE d.POID = @POID
    ORDER BY d.ID;
END
GO

PRINT 'Migration 72 — sp_Report_PO updated: SupplierAddress1 + SupplierAddress2 separate columns.';
