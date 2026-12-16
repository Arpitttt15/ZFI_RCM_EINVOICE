@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'E-Invoice RCM Tax Aggregation'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_AGG

  as select from ZI_EINV_RCM_TAX as T

{

  key T.CompanyCode,
  key T.FiscalYear,
  key T.AccountingDocument,
  key T.CompanyCodeCurrency,

      /* RCM CGST - JRC */

      cast(
        sum(
          case
            when T.TransactionKey = 'JRC'
            then get_numeric_value( T.TaxAmount )
            else 0
          end
        ) as abap.dec(23,2)
      ) as RCMCGSTAmount,

      /* RCM SGST - JRS */

      cast(
        sum(
          case
            when T.TransactionKey = 'JRS'
            then get_numeric_value( T.TaxAmount )
            else 0
          end
        ) as abap.dec(23,2)
      ) as RCMSGSTAmount,

      /* RCM IGST - JRI */

      cast(
        sum(
          case
            when T.TransactionKey = 'JRI'
            then get_numeric_value( T.TaxAmount )
            else 0
          end
        ) as abap.dec(23,2)
      ) as RCMIGSTAmount,

      /* Total RCM Tax */

      cast(
        sum(
          get_numeric_value( T.TaxAmount )
        ) as abap.dec(23,2)
      ) as TotalRCMTax,

      /* RCM Tax Code Identification */

      min( T.TaxCode ) as MinTaxCode,

      max( T.TaxCode ) as MaxTaxCode,

      count( distinct T.TaxCode ) as TaxCodeCount

}

group by

  T.CompanyCode,
  T.FiscalYear,
  T.AccountingDocument,
  T.CompanyCodeCurrency
