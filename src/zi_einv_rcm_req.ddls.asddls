@EndUserText.label: 'RCM E-Invoice Processing Request'
@AccessControl.authorizationCheck: #NOT_REQUIRED
@Metadata.ignorePropagatedAnnotations: true

define root view entity ZI_EINV_RCM_REQ
  as select from zteinv_rcm_req

  composition [0..1] of ZI_EINV_RCM_REQ_PAYLOAD
    as _Payload

{
  key bukrs         as CompanyCode,
  key docno         as AccountingDocument,
  key doc_year      as FiscalYear,
  key doc_type      as DocumentType,

      bupla         as BusinessPlace,
      gstin         as RecipientGSTIN,

      odn           as SelfInvoiceNumber,
      odn_date      as SelfInvoiceDate,

      proc_mode     as ProcessingMode,
      req_status    as RequestStatus,
      attempt_count as AttemptCount,

      created_by    as CreatedBy,
      created_on    as CreationDate,
      created_at    as CreationTime,

      changed_on    as ChangedDate,
      changed_at    as ChangedTime,

      _Payload
}
