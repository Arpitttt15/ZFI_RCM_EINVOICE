@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'RCM E-Invoice Item Tax Aggregation'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_ITEM_TAX

  as select from ZI_EINV_RCM_ITEM as J

{
  key J.CompanyCode,
  key J.FiscalYear,
  key J.AccountingDocument,
  key J.TaxItemGroup,
  key J.TaxCode,
  key J.TransactionCurrency,

      /* CGST Taxable Base - JIC */

      sum(
        case
          when J.TransactionKey = 'JIC'
            then J.TaxBaseAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as CGSTTaxBase,

      /* SGST Taxable Base - JIS */

      sum(
        case
          when J.TransactionKey = 'JIS'
            then J.TaxBaseAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as SGSTTaxBase,

      /* IGST Taxable Base - JII */

      sum(
        case
          when J.TransactionKey = 'JII'
            then J.TaxBaseAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as IGSTTaxBase,

      /* Input CGST - JIC */

      sum(
        case
          when J.TransactionKey = 'JIC'
            then J.TransactionAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as InputCGSTAmount,

      /* Input SGST - JIS */

      sum(
        case
          when J.TransactionKey = 'JIS'
            then J.TransactionAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as InputSGSTAmount,

      /* Input IGST - JII */

      sum(
        case
          when J.TransactionKey = 'JII'
            then J.TransactionAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as InputIGSTAmount,

      /* RCM CGST Liability - JRC */

      sum(
        case
          when J.TransactionKey = 'JRC'
            then J.TransactionAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as RCMCGSTAmount,

      /* RCM SGST Liability - JRS */

      sum(
        case
          when J.TransactionKey = 'JRS'
            then J.TransactionAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as RCMSGSTAmount,

      /* RCM IGST Liability - JRI */

      sum(
        case
          when J.TransactionKey = 'JRI'
            then J.TransactionAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as RCMIGSTAmount,

      /* RCM CGST in Company Code Currency */

      sum(
        case
          when J.TransactionKey = 'JRC'
            then J.CompanyCodeAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as RCMCGSTAmountCoCd,

      /* RCM SGST in Company Code Currency */

      sum(
        case
          when J.TransactionKey = 'JRS'
            then J.CompanyCodeAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as RCMSGSTAmountCoCd,

      /* RCM IGST in Company Code Currency */

      sum(
        case
          when J.TransactionKey = 'JRI'
            then J.CompanyCodeAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as RCMIGSTAmountCoCd,

      /* Company Code Currency */

      J.CompanyCodeCurrency,

      /* Input CGST Line Count */

      sum(
        case
          when J.TransactionKey = 'JIC'
            then 1
          else 0
        end
      ) as CGSTBaseLineCount,

      /* Input SGST Line Count */

      sum(
        case
          when J.TransactionKey = 'JIS'
            then 1
          else 0
        end
      ) as SGSTBaseLineCount,

      /* Input IGST Line Count */

      sum(
        case
          when J.TransactionKey = 'JII'
            then 1
          else 0
        end
      ) as IGSTBaseLineCount,

      /* Total RCM Tax Line Count */

      sum(
        case
          when J.TransactionKey = 'JRC'
            or J.TransactionKey = 'JRS'
            or J.TransactionKey = 'JRI'
          then 1
          else 0
        end
      ) as RCMTaxLineCount,

      /* Total Input Tax Line Count */

      sum(
        case
          when J.TransactionKey = 'JIC'
            or J.TransactionKey = 'JIS'
            or J.TransactionKey = 'JII'
          then 1
          else 0
        end
      ) as InputTaxLineCount,

      /* ========================================== */
      /* Taxable Base in Company Code Currency      */
      /* ========================================== */

      /* CGST Taxable Base - Local Currency */

      sum(
        case
          when J.TransactionKey = 'JIC'
            then J.TaxBaseAmountCoCd
          else cast( 0 as abap.dec(23,2) )
        end
      ) as CGSTTaxBaseCoCd,

      /* SGST Taxable Base - Local Currency */

      sum(
        case
          when J.TransactionKey = 'JIS'
            then J.TaxBaseAmountCoCd
          else cast( 0 as abap.dec(23,2) )
        end
      ) as SGSTTaxBaseCoCd,

      /* IGST Taxable Base - Local Currency */

      sum(
        case
          when J.TransactionKey = 'JII'
            then J.TaxBaseAmountCoCd
          else cast( 0 as abap.dec(23,2) )
        end
      ) as IGSTTaxBaseCoCd,

      /* ========================================== */
      /* Input GST in Company Code Currency         */
      /* ========================================== */

      /* Input CGST - Local Currency */

      sum(
        case
          when J.TransactionKey = 'JIC'
            then J.CompanyCodeAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as InputCGSTAmountCoCd,

      /* Input SGST - Local Currency */

      sum(
        case
          when J.TransactionKey = 'JIS'
            then J.CompanyCodeAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as InputSGSTAmountCoCd,

      /* Input IGST - Local Currency */

      sum(
        case
          when J.TransactionKey = 'JII'
            then J.CompanyCodeAmount
          else cast( 0 as abap.dec(23,2) )
        end
      ) as InputIGSTAmountCoCd

}

where
      J.TransactionKey = 'JIC'
   or J.TransactionKey = 'JIS'
   or J.TransactionKey = 'JII'
   or J.TransactionKey = 'JRC'
   or J.TransactionKey = 'JRS'
   or J.TransactionKey = 'JRI'

group by
  J.CompanyCode,
  J.FiscalYear,
  J.AccountingDocument,
  J.TaxItemGroup,
  J.TaxCode,
  J.TransactionCurrency,
  J.CompanyCodeCurrency

having
  sum(
    case
      when J.TransactionKey = 'JRC'
        or J.TransactionKey = 'JRS'
        or J.TransactionKey = 'JRI'
      then 1
      else 0
    end
  ) > 0
