@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'E-Invoice RCM Consumption View'
@Metadata.allowExtensions: true
@Search.searchable: true
@ObjectModel.usageType: {
    serviceQuality: #X,
    sizeCategory: #S,
    dataClass: #MIXED
}
@UI.headerInfo: {
    typeName: 'RCM E-Invoice : ExpoundTax',
    typeNamePlural: 'RCM E-Invoice Generation : ExpoundTax'
}
define root view entity ZC_BILLING_INV_RCM
  provider contract transactional_query
  as projection on ZI_BILLING_INV_RCM
{
      /* Object Page Facets */
      @UI.facet: [
        {
          id: 'RCMDetails',
          purpose: #STANDARD,
          type: #IDENTIFICATION_REFERENCE,
          label: 'RCM E-Invoice Details',
          position: 10
        },
        {
          id: 'DocumentHeader',
          purpose: #HEADER,
          type: #DATAPOINT_REFERENCE,
          targetQualifier: 'BillingDocument',
          label: 'Finance Document',
          position: 20
        },
        {
          id: 'IRNStatusHeader',
          purpose: #HEADER,
          type: #DATAPOINT_REFERENCE,
          targetQualifier: 'IrnStatus',
          label: 'IRN Status',
          position: 30
        },
        {
          id: 'CompanyCodeHeader',
          purpose: #HEADER,
          type: #DATAPOINT_REFERENCE,
          targetQualifier: 'CompanyCode',
          label: 'Company Code',
          position: 40
        },
        {
          id: 'BusinessPlaceHeader',
          purpose: #HEADER,
          type: #DATAPOINT_REFERENCE,
          targetQualifier: 'BusinessPlace',
          label: 'Business Place',
          position: 50
        },
        {
          id: 'SupplierHeader',
          purpose: #HEADER,
          type: #DATAPOINT_REFERENCE,
          targetQualifier: 'Supplier',
          label: 'Supplier',
          position: 60
        },
        {
          id: 'DocumentDateHeader',
          purpose: #HEADER,
          type: #DATAPOINT_REFERENCE,
          targetQualifier: 'BillingDocumentDate',
          label: 'Document Date',
          position: 70
        }
      ]
      /* Finance Document - Intent Based Navigation */
      @EndUserText.label: 'Finance Document'
      @Consumption.semanticObject: 'AccountingDocument'
      @Consumption.semanticObjectMapping.additionalBinding: [
        {
          localElement: 'BillingDocument',
          element: 'AccountingDocument'
        },
        {
          localElement: 'CompanyCode',
          element: 'CompanyCode'
        },
        {
          localElement: 'FiscalYear',
          element: 'FiscalYear'
        }
      ]
      @UI.lineItem: [
      {
      position: 10,
      importance: #HIGH
      },
      {
      position: 1,
      type: #FOR_ACTION,
      dataAction: 'CreateIRN',
      label: 'Create IRN',
      invocationGrouping: #ISOLATED
      },
      {
      position: 2,
      type: #FOR_ACTION,
      dataAction: 'CIRN',
      label: 'Cancel IRN',
      invocationGrouping: #ISOLATED
      },
      {
      position: 3,
      type: #FOR_ACTION,
      dataAction: 'JSON',
      label: 'Generate JSON',
      invocationGrouping: #ISOLATED
      }
      ]
      @UI.selectionField: [{ position: 30 }]
      @UI.identification: [
        {
          position: 10,
          type: #WITH_INTENT_BASED_NAVIGATION,
          semanticObjectAction: 'displayDocument'
        }
      ]
      @UI.dataPoint: {
        qualifier: 'BillingDocument',
        title: 'Finance Document'
      }
      @Search.defaultSearchElement: true
  key BillingDocument,
      /* Fiscal Year */
      @EndUserText.label: 'Fiscal Year'
      @UI.lineItem: [{ position: 20 }]
      @UI.selectionField: [{ position: 40 }]
      @UI.identification: [{ position: 20 }]
  key FiscalYear,
      /* Company Code */
      @EndUserText.label: 'Company Code'
      @UI.lineItem: [{ position: 30 }]
      @UI.selectionField: [{ position: 10 }]
      @UI.identification: [{ position: 30 }]
      @UI.dataPoint: {
        qualifier: 'CompanyCode',
        title: 'Company Code'
      }
      @Consumption.filter.mandatory: true
      @Search.defaultSearchElement: true
  key CompanyCode,
      /* IRN Status with Colour Indicator */
      @EndUserText.label: 'IRN Status'
      @UI.lineItem: [
        {
          position: 5,
          importance: #HIGH,
          criticality: 'Criticality'
        }
      ]
      @UI.selectionField: [{ position: 5 }]
      @UI.identification: [
        {
          position: 5,
          criticality: 'Criticality'
        }
      ]
      @UI.dataPoint: {
        qualifier: 'IrnStatus',
        title: 'IRN Status',
        criticality: 'Criticality'
      }
      @Search.defaultSearchElement: true
      IrnStatus1,
      /* E-Invoice Document Category */
      @EndUserText.label: 'Document Category'
      @UI.lineItem: [{ position: 6, importance: #HIGH }]
      @UI.identification: [{ position: 6 }]
      @UI.selectionField: [{ position: 6 }]
      EInvoiceDocumentCategory,

      /* Technical E-Invoice Document Type */
      @UI.hidden: true
      EInvoiceDocumentType,
      /* IRN Criticality */
      @UI.hidden: true
      Criticality,
      /* Original IRN Status */
      @EndUserText.label: 'IRN Status Code'
      @UI.hidden: true
      IrnStatus,
      /* IRN Record Count */
      @UI.hidden: true
      IRNRecordCount,
      /* Latest IRN Version */
      @EndUserText.label: 'IRN Version'
      @UI.hidden: true
      Version,
      /* Business Place from Finance Document */
      @EndUserText.label: 'Business Place'
      @UI.lineItem: [{ position: 35 }]
      @UI.selectionField: [{ position: 35 }]
      @UI.identification: [{ position: 35 }]
      @UI.dataPoint: {
        qualifier: 'BusinessPlace',
        title: 'Business Place'
      }
      @Consumption.valueHelpDefinition: [
        {
          entity: {
            name: 'I_BusinessPlaceVH',
            element: 'BusinessPlace'
          },
          additionalBinding: [
            {
              localElement: 'CompanyCode',
              element: 'CompanyCode',
              usage: #FILTER
            }
          ]
        }
      ]
      BusinessPlace,
      /* Business Place Count */
      @UI.hidden: true
      BusinessPlaceCount,
      /* Business Place Validation Status */
      @EndUserText.label: 'Business Place Status'
      @UI.lineItem: [{ position: 36 }]
      @UI.identification: [{ position: 36 }]
      BusinessPlaceStatus,
      /* Business Place Stored in IRN Reference */
      @EndUserText.label: 'IRN Business Place'
      @UI.hidden: true
      IRNBusinessPlace,
      /* Document Date */
      @EndUserText.label: 'Document Date'
      @UI.lineItem: [{ position: 40 }]
      @UI.selectionField: [{ position: 50 }]
      @UI.identification: [{ position: 40 }]
      @UI.dataPoint: {
        qualifier: 'BillingDocumentDate',
        title: 'Document Date'
      }
      BillingDocumentDate,
      /* Posting Date */
      @EndUserText.label: 'Posting Date'
      @UI.lineItem: [{ position: 50 }]
      @UI.selectionField: [{ position: 20 }]
      @UI.identification: [{ position: 50 }]
      @Consumption.filter.mandatory: true
      @Consumption.filter.selectionType: #INTERVAL
      PostingDate,
      /* Finance Document Type */
      @EndUserText.label: 'FI Document Type'
      @UI.lineItem: [{ position: 60 }]
      @UI.selectionField: [{ position: 60 }]
      @UI.identification: [{ position: 60 }]
      BillingDocumentType,
      /* Supplier */
      @EndUserText.label: 'Supplier'
      @UI.lineItem: [{ position: 70 }]
      @UI.selectionField: [{ position: 70 }]
      @UI.identification: [{ position: 70 }]
      @UI.dataPoint: {
        qualifier: 'Supplier',
        title: 'Supplier'
      }
      @Consumption.valueHelpDefinition: [
        {
          entity: {
            name: 'I_Supplier',
            element: 'Supplier'
          }
        }
      ]
      @Search.defaultSearchElement: true
      Supplier,
      /* Supplier Name */
      @EndUserText.label: 'Supplier Name'
      @UI.lineItem: [{ position: 80, importance: #HIGH }]
      @UI.identification: [{ position: 80 }]
      @Search.defaultSearchElement: true
      SupplierName,
      /* Business Partner */
      @EndUserText.label: 'Business Partner'
      @UI.hidden: true
      BusinessPartner,
      /* Supplier GSTIN */
      @EndUserText.label: 'Supplier GSTIN'
      @UI.lineItem: [{ position: 90 }]
      @UI.selectionField: [{ position: 80 }]
      @UI.identification: [{ position: 90 }]
      SupplierGSTIN,
      /* Unregistered Supplier Indicator */
      @EndUserText.label: 'Unregistered Supplier'
      @UI.hidden: true
      IsUnregistered,
      /* Supplier Count */
      @UI.hidden: true
      SupplierCount,
      /* RCM Tax Code */
      @EndUserText.label: 'RCM Tax Code'
      @UI.lineItem: [{ position: 100 }]
      @UI.selectionField: [{ position: 90 }]
      @UI.identification: [{ position: 100 }]
      TaxCode,
      /* Minimum Tax Code */
      @EndUserText.label: 'Minimum Tax Code'
      @UI.hidden: true
      MinTaxCode,
      /* Maximum Tax Code */
      @EndUserText.label: 'Maximum Tax Code'
      @UI.hidden: true
      MaxTaxCode,
      /* Tax Code Count */
      @EndUserText.label: 'Tax Code Count'
      @UI.lineItem: [{ position: 110 }]
      @UI.identification: [{ position: 110 }]
      TaxCodeCount,
      /* Company Code Currency */
      @EndUserText.label: 'Currency'
      @UI.lineItem: [{ position: 120 }]
      @UI.identification: [{ position: 120 }]
      CompanyCodeCurrency,
      /* Supplier Amount */
      @EndUserText.label: 'Supplier Amount'
      @UI.lineItem: [{ position: 130 }]
      @UI.identification: [{ position: 130 }]
      SupplierAmount,
      /* RCM CGST - JRC */
      @EndUserText.label: 'RCM CGST (JRC)'
      @UI.lineItem: [{ position: 140 }]
      @UI.identification: [{ position: 140 }]
      RCMCGSTAmount,
      /* RCM SGST - JRS */
      @EndUserText.label: 'RCM SGST (JRS)'
      @UI.lineItem: [{ position: 150 }]
      @UI.identification: [{ position: 150 }]
      RCMSGSTAmount,
      /* RCM IGST - JRI */
      @EndUserText.label: 'RCM IGST (JRI)'
      @UI.lineItem: [{ position: 160 }]
      @UI.identification: [{ position: 160 }]
      RCMIGSTAmount,
      /* Total RCM Tax */
      @EndUserText.label: 'Total RCM Tax'
      @UI.lineItem: [{ position: 170, importance: #HIGH }]
      @UI.identification: [{ position: 170 }]
      TotalRCMTax,
      /* Official Document Number */
      @EndUserText.label: 'Self-Invoice Number'
      @UI.lineItem: [{ position: 175 }]
      @UI.selectionField: [{ position: 105 }]
      @UI.identification: [{ position: 175 }]
      @Search.defaultSearchElement: true
      Odn,
      /* Official Document Date */
      @EndUserText.label: 'Self-Invoice Date'
      @UI.lineItem: [{ position: 176 }]
      @UI.selectionField: [{ position: 110 }]
      @UI.identification: [{ position: 176 }]
      OdnDate,
      /* Invoice Reference Number */
      @EndUserText.label: 'IRN'
      @UI.lineItem: [{ position: 177 }]
      @UI.selectionField: [{ position: 120 }]
      @UI.identification: [{ position: 177 }]
      @Search.defaultSearchElement: true
      Irn,
      /* Acknowledgment Number */
      @EndUserText.label: 'Acknowledgment No.'
      @UI.lineItem: [{ position: 178 }]
      @UI.selectionField: [{ position: 130 }]
      @UI.identification: [{ position: 178 }]
      AckNo,
      /* Acknowledgment Date */
      @EndUserText.label: 'Acknowledgment Date'
      @UI.lineItem: [{ position: 179 }]
      @UI.selectionField: [{ position: 140 }]
      @UI.identification: [{ position: 179 }]
      AckDate,
      /* Existing E-Invoice Log Status */
      @EndUserText.label: 'Original Log Status'
      @UI.lineItem: [{ position: 180 }]
      @UI.selectionField: [{ position: 100 }]
      @Search.defaultSearchElement: true
      LogStatus,
      /* Cancellation Date */
      @EndUserText.label: 'IRN Cancellation Date'
      @UI.lineItem: [{ position: 185 }]
      @UI.selectionField: [{ position: 150 }]
      @UI.identification: [{ position: 185 }]
      CancelDate,
      /* Created By */
      @EndUserText.label: 'IRN Created By'
      @UI.selectionField: [{ position: 160 }]
      @UI.identification: [{ position: 210 }]
      Ernam,
      /* Creation Date */
      @EndUserText.label: 'IRN Creation Date'
      @UI.selectionField: [{ position: 170 }]
      @UI.identification: [{ position: 220 }]
      Erdat,
      /* Creation Time */
      @EndUserText.label: 'IRN Creation Time'
      @UI.identification: [{ position: 230 }]
      Erzet,
      /* Signed Invoice */
      @EndUserText.label: 'Signed Invoice'
      @UI.hidden: true
      SignedInv,
      /* Signed QR Code */
      @EndUserText.label: 'Signed QR Code'
      @UI.hidden: true
      SignedQrcode,
      /* Existing E-Invoice Response */
      @EndUserText.label: 'Original Log Response'
      @UI.identification: [{ position: 200 }]
      @UI.multiLineText: true
      MSG,
      /* Existing E-Invoice JSON */
      @EndUserText.label: 'JSON'
      @UI.identification: [{ position: 190 }]
      @UI.multiLineText: true
      EinvJson,
      @UI.lineItem: [{
        position: 200,
        label: 'Processing Status',
        criticality: 'RcmRequestCriticality'
      }]
      @UI.selectionField: [{
        position: 200
      }]
      RcmRequestStatus,
      @UI.lineItem: [{
        position: 210,
        label: 'Processing Attempts'
      }]
      RcmAttemptCount,
      @UI.hidden: true
      RcmRequestMode,
      @UI.hidden: true
      RcmRequestCriticality,

      /* Independent cancellation request information */
      @EndUserText.label: 'Cancellation Request Status'
      @UI.lineItem: [{ position: 220, criticality: 'RcmCancelCriticality' }]
      @UI.selectionField: [{ position: 210 }]
      @UI.identification: [{ position: 240, criticality: 'RcmCancelCriticality' }]
      RcmCancelStatus,

      @EndUserText.label: 'Cancellation Reason'
      @UI.identification: [{ position: 250 }]
      RcmCancelReason,

      @EndUserText.label: 'Cancellation Remarks'
      @UI.identification: [{ position: 260 }]
      @UI.multiLineText: true
      RcmCancelRemarks,

      @EndUserText.label: 'Cancellation Message'
      @UI.identification: [{ position: 270 }]
      @UI.multiLineText: true
      RcmCancelMessage,

      @EndUserText.label: 'Cancellation Attempts'
      @UI.identification: [{ position: 280 }]
      RcmCancelAttempts,

      @EndUserText.label: 'Cancellation Error Code'
      @UI.identification: [{ position: 290 }]
      RcmCancelErrorCode,

      @UI.hidden: true
      RcmCancelCriticality
}
