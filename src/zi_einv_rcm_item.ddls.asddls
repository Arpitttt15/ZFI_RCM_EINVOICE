@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'RCM E-Invoice Accounting Item Details'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_ITEM

  as select from I_OperationalAcctgDocItem as J

{

  key J.CompanyCode,
  key J.FiscalYear,
  key J.AccountingDocument,
  key J.AccountingDocumentItem,

      J.AccountingDocumentType,

      J.BusinessPlace,

      J.FinancialAccountType,

      J.Supplier,

      J.GLAccount,

      J.TaxItemGroup,

      J.TaxCode,

      J.TransactionTypeDetermination as TransactionKey,


      /* Purchase Order Reference */

      J.PurchasingDocument           as PurchaseOrder,

      J.PurchasingDocumentItem       as PurchaseOrderItem,


      /* PO / Non-PO Classification */

      case
        when J.PurchasingDocument = ''
          then 'NON_PO'
        else 'PO'
      end                            as ProcurementType,


      /* Journal Entry Item Description */

      J.DocumentItemText,


      /* Assignment Reference */

      J.AssignmentReference,


      /* Standard SAP HSN/SAC */

      J.IN_HSNOrSACCode              as StandardHSNOrSACCode,


      /* Final HSN/SAC Determination */

      case
        when J.PurchasingDocument <> ''
          then cast(
            J.IN_HSNOrSACCode
            as abap.char(18)
          )
        else cast(
            J.AssignmentReference
            as abap.char(18)
          )
      end                            as HSNOrSACCode,


      /* HSN/SAC Source */

      case
        when J.PurchasingDocument <> ''
          then 'SYSTEM'
        else 'ASSIGNMENT'
      end                            as HSNSource,


      /* Product and Plant */

      J.Product,

      J.Plant,


      /* Original SAP Quantity and UOM */

      @Semantics.quantity.unitOfMeasure: 'BaseUnit'
      J.Quantity,

      J.BaseUnit,


      /* E-Invoice Quantity */

      case
        when J.PurchasingDocument = ''
          then cast( 1 as abap.dec(23,3) )
        else cast(
            get_numeric_value( J.Quantity )
            as abap.dec(23,3)
          )
      end                            as EInvoiceQuantity,


      /* Currency Details */

      J.TransactionCurrency,

      J.CompanyCodeCurrency,


      /* Taxable Base in Transaction Currency */

      cast(
        get_numeric_value(
          J.TaxBaseAmountInTransCrcy
        ) as abap.dec(23,2)
      )                              as TaxBaseAmount,

      /* Taxable Base in Company Code Currency */

      cast(
        get_numeric_value(
          J.TaxBaseAmountInCoCodeCrcy
        ) as abap.dec(23,2)
      )                              as TaxBaseAmountCoCd,


      /* Amount in Transaction Currency */

      cast(
        get_numeric_value(
          J.AmountInTransactionCurrency
        ) as abap.dec(23,2)
      )                              as TransactionAmount,


      /* Amount in Company Code Currency */

      cast(
        get_numeric_value(
          J.AmountInCompanyCodeCurrency
        ) as abap.dec(23,2)
      )                              as CompanyCodeAmount,


      /* Debit Credit Indicator */

      J.DebitCreditCode,


      /* RCM Tax Classification */

      case

        when J.TransactionTypeDetermination = 'JRC'
          then 'CGST'

        when J.TransactionTypeDetermination = 'JRS'
          then 'SGST'

        when J.TransactionTypeDetermination = 'JRI'
          then 'IGST'

        else ''

      end                            as RCMTaxType

}

where
     J.AccountingDocumentType = 'RE'
  or J.AccountingDocumentType = 'VI'
  or J.AccountingDocumentType = 'RR'
  or J.AccountingDocumentType = 'VN'
