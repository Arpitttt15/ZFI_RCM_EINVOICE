@EndUserText.label: 'RCM E-Invoice JSON Persistence'
@AccessControl.authorizationCheck: #NOT_REQUIRED
@Metadata.ignorePropagatedAnnotations: true

define root view entity ZI_EINV_RCM_STORE
  as select from ztsd_einv_json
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
      ewb_can_json  as EwbCancellationJson
}
