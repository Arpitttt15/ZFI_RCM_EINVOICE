@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'E-Invoice RCM Supplier Details'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_SUPPLIER

  as select from I_JournalEntryItem as J

{

  key J.CompanyCode,
  key J.FiscalYear,
  key J.AccountingDocument,
  key J.CompanyCodeCurrency,

      /* Supplier Identification */

      min( J.Supplier )            as Supplier,

      /* Number of Suppliers in Finance Document */

      count( distinct J.Supplier ) as SupplierCount,

      /* Supplier Amount in Company Code Currency */

      cast(
        sum(
          get_numeric_value(
            J.AmountInCompanyCodeCurrency
          )
        ) as abap.dec(23,2)
      )                            as SupplierAmount,
      /* Supplier posting direction */

      min( J.DebitCreditCode )     as MinDebitCreditCode,

      max( J.DebitCreditCode )     as MaxDebitCreditCode,

      /* Signed supplier line amount validation */

      min(
        get_numeric_value(
          J.AmountInCompanyCodeCurrency
        )
      )                            as MinSupplierAmount,

      max(
        get_numeric_value(
          J.AmountInCompanyCodeCurrency
        )
      )                            as MaxSupplierAmount


}

where
      J.Ledger               =  '0L'
  and J.Supplier             <> ''
  and J.FinancialAccountType =  'K'

group by

  J.CompanyCode,
  J.FiscalYear,
  J.AccountingDocument,
  J.CompanyCodeCurrency
