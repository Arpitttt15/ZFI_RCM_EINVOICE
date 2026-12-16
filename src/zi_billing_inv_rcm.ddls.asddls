@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'E-Invoice RCM Interface'
@Metadata.ignorePropagatedAnnotations: true
define root view entity ZI_BILLING_INV_RCM
  as select from    I_JournalEntry       as H
  /* RCM Tax Aggregation */
    inner join      ZI_EINV_RCM_AGG      as T   on  H.CompanyCode        = T.CompanyCode
                                                and H.FiscalYear         = T.FiscalYear
                                                and H.AccountingDocument = T.AccountingDocument
  /* Supplier Accounting Details */
    inner join      ZI_EINV_RCM_SUPPLIER as S   on  H.CompanyCode         = S.CompanyCode
                                                and H.FiscalYear          = S.FiscalYear
                                                and H.AccountingDocument  = S.AccountingDocument
                                                and T.CompanyCodeCurrency = S.CompanyCodeCurrency
  /* Supplier GST Registration */
    inner join      ZI_EINV_RCM_GSTIN    as G   on S.Supplier = G.Supplier
  /* Business Place from Finance Document */
    left outer join ZI_EINV_RCM_BUPLA    as B   on  H.CompanyCode        = B.CompanyCode
                                                and H.FiscalYear         = B.FiscalYear
                                                and H.AccountingDocument = B.AccountingDocument
  /* Latest IRN Record Validation */
    left outer join ZI_EINV_RCM_IRN_CHK  as C   on  H.CompanyCode            = C.Bukrs
                                                and H.AccountingDocument     = C.Docno
                                                and H.FiscalYear             = C.DocYear
                                                and H.AccountingDocumentType = C.DocType
  /* Current IRN Details */
    left outer join ZI_EINV_RCM_IRN      as R   on  H.CompanyCode            = R.Bukrs
                                                and H.AccountingDocument     = R.Docno
                                                and H.FiscalYear             = R.DocYear
                                                and H.AccountingDocumentType = R.DocType
  /* Existing E-Invoice Log Table */
    left outer join ztsd_ei_log          as L   on  H.CompanyCode            = L.bukrs
                                                and H.AccountingDocument     = L.docno
                                                and H.FiscalYear             = L.doc_year
                                                and H.AccountingDocumentType = L.doc_type
  /* Existing E-Invoice JSON Table */
    left outer join ztsd_einv_json       as P   on  H.CompanyCode            = P.bukrs
                                                and H.AccountingDocument     = P.docno
                                                and H.FiscalYear             = P.doc_year
                                                and H.AccountingDocumentType = P.doc_type
  /* Productive use to get status from std cds also */
    left outer join ZI_EINV_RCM_REQ      as Rq  on  Rq.CompanyCode        = H.CompanyCode
                                                and Rq.AccountingDocument = H.AccountingDocument
                                                and Rq.FiscalYear         = H.FiscalYear
                                                and Rq.DocumentType       = H.AccountingDocumentType
  /* Independent RCM cancellation request; client handling is implicit */
    left outer join zteinv_rcm_can       as Can on  Can.bukrs    = H.CompanyCode
                                                and Can.docno    = H.AccountingDocument
                                                and Can.doc_year = H.FiscalYear
                                                and Can.doc_type = H.AccountingDocumentType
{
      /* Finance Document Keys */
  key H.AccountingDocument                              as BillingDocument,
  key H.FiscalYear,
  key H.CompanyCode,
      /* Finance Document Header */
      H.DocumentDate                                    as BillingDocumentDate,
      H.PostingDate,
      H.AccountingDocumentType                          as BillingDocumentType,
      /* Supplier Details */
      S.Supplier,
      G.SupplierName,
      G.BusinessPartner,
      G.SupplierGSTIN,
      G.IsUnregistered,
      S.SupplierCount,
      /* RCM Tax Code */
      case
        when T.TaxCodeCount = 1
          then T.MinTaxCode
        else ''
      end                                               as TaxCode,
      T.MinTaxCode,
      T.MaxTaxCode,
      T.TaxCodeCount,
      /* Company Code Currency */
      T.CompanyCodeCurrency,
      /* Supplier Amount */
      S.SupplierAmount,
      /* E-Invoice Document Type */
      @EndUserText.label: 'E-Invoice Document Type'
      case
        when S.SupplierCount = 1
         and S.MaxSupplierAmount < 0
          then 'INV'

        when S.SupplierCount = 1
         and S.MinSupplierAmount > 0
          then 'CRN'

        else ''
      end                                               as EInvoiceDocumentType,

      /* E-Invoice Document Category */
      @EndUserText.label: 'Document Category'
      case
        when S.SupplierCount = 1
         and S.MaxSupplierAmount < 0
          then 'Invoice'

        when S.SupplierCount = 1
         and S.MinSupplierAmount > 0
          then 'Credit Note'

        else 'Review Required'
      end                                               as EInvoiceDocumentCategory,
      /* RCM CGST - JRC */
      T.RCMCGSTAmount,
      /* RCM SGST - JRS */
      T.RCMSGSTAmount,
      /* RCM IGST - JRI */
      T.RCMIGSTAmount,
      /* Total RCM Tax */
      T.TotalRCMTax,
      /* IRN Record Validation */
      coalesce(
        C.IRNRecordCount,
        0
      )                                                 as IRNRecordCount,
      /* Latest IRN Version */
      C.Version                                         as Version,
      /* Business Place from Finance Document */
      case
        when B.BusinessPlaceCount = 1
          then B.BusinessPlace
        else ''
      end                                               as BusinessPlace,
      coalesce(
        B.BusinessPlaceCount,
        0
      )                                                 as BusinessPlaceCount,
      /* Business Place stored during IRN Generation */
      R.Bupla                                           as IRNBusinessPlace,
      /* Business Place Validation */
      case
        when B.BusinessPlaceCount > 1
          then 'Multiple Business Places'
        when B.BusinessPlaceCount = 1
          then 'Valid'
        else 'Business Place Missing'
      end                                               as BusinessPlaceStatus,
      /* Official Document Details */
      R.Odn,
      R.OdnDate,
      /* IRN Details */
      R.Irn,
      R.IrnStatus,
      /* Acknowledgment Details */
      R.AckNo,
      R.AckDate,
      /* Cancellation Details */
      R.CancelDate,
      /* IRN Creation Details */
      R.Ernam,
      R.Erdat,
      R.Erzet,
      /* Signed Invoice and QR Code */
      R.SignedInv,
      R.SignedQrcode,
      /* IRN Status Description */
      case
        when C.IRNRecordCount > 1
          then 'IRN Conflict'
        when C.Docno is null
          then 'Pending'
        when R.IrnStatus = 'ACT'
          then 'Active'
        when R.IrnStatus = 'CAN'
          then 'Cancelled'
        else 'Review Required'
      end                                               as IrnStatus1,
      /* IRN Status Criticality */
      case
        when C.IRNRecordCount > 1
          then 1
        when C.Docno is null
          then 2
        when R.IrnStatus = 'ACT'
          then 3
        when R.IrnStatus = 'CAN'
          then 1
        else 1
      end                                               as Criticality,
      /* Existing E-Invoice Log */
      L.status                                          as LogStatus,
      L.message                                         as MSG,
      /* Existing E-Invoice JSON */
      P.einv_json                                       as EinvJson,
      @EndUserText.label: 'Processing Status'
      coalesce(
        Rq.RequestStatus,
        cast( 'NOT_QUEUED' as abap.char(12) )
      )                                                 as RcmRequestStatus,
      @EndUserText.label: 'Processing Mode'
      Rq.ProcessingMode                                 as RcmRequestMode,
      @EndUserText.label: 'Processing Attempts'
      coalesce(
        Rq.AttemptCount,
        0
      )                                                 as RcmAttemptCount,
      @EndUserText.label: 'Processing Criticality'
      case
        when Rq.RequestStatus = 'SUCCESS'
          then 3
        when Rq.RequestStatus = 'REJECTED'
          then 1
        when Rq.RequestStatus = 'PREP_ERROR'
          then 1
        when Rq.RequestStatus = 'UNKNOWN'
          then 2
        when Rq.RequestStatus = 'PROCESSING'
          then 2
        when Rq.RequestStatus = 'QUEUED'
          then 2
        else 0
      end                                               as RcmRequestCriticality,

      /* Cancellation request status (not the statutory IRN status) */
      @EndUserText.label: 'Cancellation Request Status'
      coalesce( Can.req_status,
                cast( 'NOT_QUEUED' as abap.char(12) ) ) as RcmCancelStatus,
      @EndUserText.label: 'Cancellation Reason'
      Can.cancel_reason                                 as RcmCancelReason,
      @EndUserText.label: 'Cancellation Remarks'
      Can.cancel_remarks                                as RcmCancelRemarks,
      @EndUserText.label: 'Cancellation Message'
      Can.message                                       as RcmCancelMessage,
      @EndUserText.label: 'Cancellation Attempts'
      coalesce( Can.attempt_count, 0 )                  as RcmCancelAttempts,
      @EndUserText.label: 'Cancellation Error Code'
      Can.error_code                                    as RcmCancelErrorCode,
      @EndUserText.label: 'Cancellation Criticality'
      case
        when Can.req_status = 'CANCELLED' then 3
        when Can.req_status = 'REJECTED' then 1
        when Can.req_status = 'PREP_ERROR' then 1
        when Can.req_status = 'UNKNOWN' then 2
        when Can.req_status = 'PROCESSING' then 2
        else 0
      end                                               as RcmCancelCriticality
}
where
       G.IsUnregistered         = 'X'
  and  S.SupplierCount          = 1
  and(
       H.AccountingDocumentType = 'RE'
    or H.AccountingDocumentType = 'VI'
    or H.AccountingDocumentType = 'RR'
    or H.AccountingDocumentType = 'VN'
  )
