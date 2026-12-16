@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'RCM E-Invoice Business Place'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_BUPLA

  as select from I_OperationalAcctgDocItem as J

{

  key J.CompanyCode,

  key J.FiscalYear,

  key J.AccountingDocument,

      min( J.BusinessPlace ) as BusinessPlace,

      count(
        distinct J.BusinessPlace
      ) as BusinessPlaceCount

}

where
  J.BusinessPlace <> ''

group by

  J.CompanyCode,
  J.FiscalYear,
  J.AccountingDocument
