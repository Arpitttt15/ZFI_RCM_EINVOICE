@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'E-Invoice RCM Tax Line Items'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_TAX

  as select from I_JournalEntryItem as J

{
  key J.CompanyCode,
  key J.FiscalYear,
  key J.AccountingDocument,
  key J.Ledger,
  key J.LedgerGLLineItem,

      J.AccountingDocumentItem,
      J.AccountingDocumentType,
      J.PostingDate,
      J.DocumentDate,

      J.TaxCode,

      J.TransactionTypeDetermination as TransactionKey,

      J.GLAccount,

      J.DebitCreditCode,

      J.CompanyCodeCurrency,

      @Semantics.amount.currencyCode: 'CompanyCodeCurrency'
      J.AmountInCompanyCodeCurrency  as TaxAmount,

      J.TransactionCurrency,

      @Semantics.amount.currencyCode: 'TransactionCurrency'
      J.AmountInTransactionCurrency  as TaxAmountInTransCurrency

}

where
       J.Ledger                       = '0L'
  and(
       J.TransactionTypeDetermination = 'JRC'
    or J.TransactionTypeDetermination = 'JRS'
    or J.TransactionTypeDetermination = 'JRI'
  )
