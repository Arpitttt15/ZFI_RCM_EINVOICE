@EndUserText.label: 'RCM Processing Request JSON'
@AccessControl.authorizationCheck: #NOT_REQUIRED
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_REQ_PAYLOAD
  as select from ztsd_einv_json

  association to parent ZI_EINV_RCM_REQ as _Request

  on  $projection.CompanyCode        = _Request.CompanyCode

  and $projection.AccountingDocument = _Request.AccountingDocument

  and $projection.FiscalYear         = _Request.FiscalYear

  and $projection.DocumentType       = _Request.DocumentType

{
  key bukrs         as CompanyCode,
  key docno         as AccountingDocument,
  key doc_year      as FiscalYear,
  key doc_type      as DocumentType,

      erdat         as CreationDate,
      uzeit         as CreationTime,

      einv_json     as JsonPayload,
      ewb_json      as EwbJson,
      einv_can_json as CancellationJson,
      ewb_can_json  as EwbCancellationJson,

      _Request
}
