CLASS zcl_einv_rcm DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC
  GLOBAL FRIENDS zcl_einv_rcm_result_tx.
  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.
    CONSTANTS:
      gc_success     TYPE c LENGTH 1 VALUE 'S',
      gc_error       TYPE c LENGTH 1 VALUE 'E',
      gc_freight_key TYPE c LENGTH 3 VALUE 'FR1',
      gc_freight_sac TYPE c LENGTH 4 VALUE '9967',
      gc_default_uom TYPE c LENGTH 3 VALUE 'NOS'.
    TYPES:
      ty_header   TYPE zi_billing_inv_rcm,
      ty_amount   TYPE p LENGTH 13 DECIMALS 2,
      ty_quantity TYPE p LENGTH 13 DECIMALS 3,
      ty_rate     TYPE p LENGTH 5 DECIMALS 2,
      ty_items    TYPE STANDARD TABLE OF
        zi_einv_rcm_item WITH EMPTY KEY,
      ty_taxes    TYPE STANDARD TABLE OF
        zi_einv_rcm_item_tax WITH EMPTY KEY.
    CONSTANTS gc_tolerance TYPE ty_amount VALUE '0.01'.
    TYPES:
      BEGIN OF ty_item,
        slno               TYPE string,
        prddesc            TYPE string,
        isservc            TYPE c LENGTH 1,
        hsncd              TYPE string,
        qty                TYPE ty_quantity,
        unit               TYPE string,
        unitprice          TYPE ty_amount,
        totamt             TYPE ty_amount,
        discount           TYPE ty_amount,
        assamt             TYPE ty_amount,
        gstrt              TYPE ty_rate,
        igstamt            TYPE ty_amount,
        cgstamt            TYPE ty_amount,
        sgstamt            TYPE ty_amount,
        cesrt              TYPE ty_rate,
        cesamt             TYPE ty_amount,
        cesnonadvlamt      TYPE ty_amount,
        statecesrt         TYPE ty_rate,
        statecesamt        TYPE ty_amount,
        statecesnonadvlamt TYPE ty_amount,
        othchrg            TYPE ty_amount,
        totitemval         TYPE ty_amount,
      END OF ty_item,
      ty_itemlist TYPE STANDARD TABLE OF
        ty_item WITH EMPTY KEY.
    TYPES:
      BEGIN OF ty_values,
        assval    TYPE ty_amount,
        cgstval   TYPE ty_amount,
        sgstval   TYPE ty_amount,
        igstval   TYPE ty_amount,
        cesval    TYPE ty_amount,
        stcesval  TYPE ty_amount,
        discount  TYPE ty_amount,
        othchrg   TYPE ty_amount,
        rndoffamt TYPE ty_amount,
        totinvval TYPE ty_amount,
      END OF ty_values.
    TYPES:
      BEGIN OF ty_payload,
        itemlist TYPE ty_itemlist,
        valdtls  TYPE ty_values,
      END OF ty_payload.
    METHODS get_document_data
      IMPORTING
        im_bukrs   TYPE bukrs
        im_docno   TYPE zei_j_1ig_docno
        im_year    TYPE gjahr
      EXPORTING
        es_header  TYPE ty_header
        et_items   TYPE ty_items
        et_taxes   TYPE ty_taxes
        ev_status  TYPE c
        ev_message TYPE string.
    METHODS get_recipient_gstin
      IMPORTING
        im_bukrs   TYPE bukrs
        im_bupla   TYPE bupla
      EXPORTING
        ev_gstin   TYPE string
        ev_status  TYPE c
        ev_message TYPE string.
    METHODS prepare_items
      IMPORTING
        it_items     TYPE ty_items
        it_taxes     TYPE ty_taxes
        im_einv_type TYPE zi_billing_inv_rcm-einvoicedocumenttype
          DEFAULT 'INV'
      EXPORTING
        et_itemlist  TYPE ty_itemlist
        es_values    TYPE ty_values
        ev_status    TYPE c
        ev_message   TYPE string.
    METHODS create_item_json
      IMPORTING
        im_bukrs   TYPE bukrs
        im_docno   TYPE zei_j_1ig_docno
        im_year    TYPE gjahr
      EXPORTING
        ev_json    TYPE string
        ev_status  TYPE c
        ev_message TYPE string.
    " Read-only domestic RCM preview. No IRN call or persistence.
    METHODS create_full_json_preview
      IMPORTING
        im_bukrs   TYPE bukrs
        im_docno   TYPE zei_j_1ig_docno
        im_year    TYPE gjahr
      EXPORTING
        ev_json    TYPE string
        ev_status  TYPE c
        ev_message TYPE string.
    TYPES:
      BEGIN OF ty_http_result,
        status         TYPE c LENGTH 1,
        post_attempted TYPE abap_bool,
        http_code      TYPE i,
        response_body  TYPE string,
        message        TYPE string,
      END OF ty_http_result.

    "==================================================
    " Read-only live IRN safety switch
    "==================================================
    CLASS-METHODS is_live_irn_enabled
      RETURNING
        VALUE(rv_enabled) TYPE abap_bool.


  PROTECTED SECTION.
  PRIVATE SECTION.
    TYPES:
      BEGIN OF ty_trandtls,
        taxsch      TYPE string,
        suptyp      TYPE string,
        regrev      TYPE string,
        igstonintra TYPE string,
      END OF ty_trandtls,
      BEGIN OF ty_docdtls,
        typ TYPE string,
        no  TYPE string,
        dt  TYPE string,
      END OF ty_docdtls,
      BEGIN OF ty_sellerdtls,
        gstin TYPE string,
        lglnm TYPE string,
        addr1 TYPE string,
        loc   TYPE string,
        pin   TYPE i,
        stcd  TYPE string,
      END OF ty_sellerdtls,
      BEGIN OF ty_buyerdtls,
        gstin TYPE string,
        lglnm TYPE string,
        pos   TYPE string,
        addr1 TYPE string,
        loc   TYPE string,
        pin   TYPE i,
        stcd  TYPE string,
      END OF ty_buyerdtls,
      BEGIN OF ty_full_payload,
        version    TYPE string,
        trandtls   TYPE ty_trandtls,
        docdtls    TYPE ty_docdtls,
        sellerdtls TYPE ty_sellerdtls,
        buyerdtls  TYPE ty_buyerdtls,
        itemlist   TYPE ty_itemlist,
        valdtls    TYPE ty_values,
      END OF ty_full_payload.

    METHODS determine_state_code
      IMPORTING im_region  TYPE i_supplier-region
      EXPORTING ev_state   TYPE string
                ev_status  TYPE c
                ev_message TYPE string.
    METHODS validate_party_address
      IMPORTING im_name        TYPE string
                im_street      TYPE string
                im_city        TYPE string
                im_postal_code TYPE string
      EXPORTING ev_pin         TYPE i
                ev_status      TYPE c
                ev_message     TYPE string.
    METHODS get_seller_details
      IMPORTING
        is_header         TYPE ty_header
      EXPORTING
        es_seller         TYPE ty_sellerdtls
        ev_origin_country TYPE string
        ev_status         TYPE c
        ev_message        TYPE string.
    METHODS get_buyer_details
      IMPORTING is_header  TYPE ty_header
      EXPORTING es_buyer   TYPE ty_buyerdtls
                ev_status  TYPE c
                ev_message TYPE string.
    METHODS prepare_tran_details
      IMPORTING
        is_seller         TYPE ty_sellerdtls
        is_buyer          TYPE ty_buyerdtls
        it_items          TYPE ty_itemlist
        im_origin_country TYPE string OPTIONAL
      EXPORTING
        es_tran           TYPE ty_trandtls
        ev_status         TYPE c
        ev_message        TYPE string.
    METHODS prepare_doc_details
      IMPORTING im_docno     TYPE zei_j_1ig_docno
                im_bukrs     TYPE bukrs
                im_year      TYPE gjahr
                im_date      TYPE datum
                im_einv_type TYPE zi_billing_inv_rcm-einvoicedocumenttype
      EXPORTING es_doc       TYPE ty_docdtls
                ev_status    TYPE c
                ev_message   TYPE string.
    METHODS serialize_full_json
      IMPORTING
        is_payload        TYPE ty_full_payload
        im_origin_country TYPE string OPTIONAL
      RETURNING
        VALUE(rv_json)    TYPE string.

    CONSTANTS:
      gc_tax_country    TYPE c LENGTH 3 VALUE 'IN',
      gc_tax_procedure  TYPE c LENGTH 6 VALUE '0TXIN',
      gc_schema_version TYPE string VALUE '1.1'.

    METHODS determine_gst_rate
      IMPORTING
        im_taxcode   TYPE zi_einv_rcm_item_tax-taxcode
        im_tax_date  TYPE datum
      EXPORTING
        ev_cgst_rate TYPE ty_rate
        ev_sgst_rate TYPE ty_rate
        ev_igst_rate TYPE ty_rate
        ev_status    TYPE c
        ev_message   TYPE string.

    TYPES:
      BEGIN OF ty_prepared_item,
        item          TYPE ty_item,
        taxcode       TYPE zi_einv_rcm_item-taxcode,
        freight       TYPE abap_bool,
        businessplace TYPE bupla,
      END OF ty_prepared_item,
      ty_prepared_items TYPE STANDARD TABLE OF
        ty_prepared_item WITH EMPTY KEY.
    METHODS determine_tax
      IMPORTING
        VALUE(is_tax) TYPE zi_einv_rcm_item_tax
        im_einv_type  TYPE zi_billing_inv_rcm-einvoicedocumenttype
          DEFAULT 'INV'
      EXPORTING
        ev_base       TYPE ty_amount
        ev_cgst       TYPE ty_amount
        ev_sgst       TYPE ty_amount
        ev_igst       TYPE ty_amount
        ev_rate       TYPE ty_rate
        ev_status     TYPE c
        ev_message    TYPE string.
    METHODS determine_uom
      IMPORTING
        is_item    TYPE zi_einv_rcm_item
      EXPORTING
        ev_uom     TYPE string
        ev_status  TYPE c
        ev_message TYPE string.
    METHODS consolidate_freight
      CHANGING
        ct_items TYPE ty_prepared_items.
    METHODS calculate_totals
      IMPORTING
        it_itemlist      TYPE ty_itemlist
      RETURNING
        VALUE(rs_values) TYPE ty_values.
    METHODS serialize_json
      IMPORTING
        is_payload     TYPE ty_payload
      RETURNING
        VALUE(rv_json) TYPE string.
    CONSTANTS gc_live_irn_enabled
TYPE abap_bool VALUE abap_true.

    METHODS submit_irn_http
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
        iv_expected_json TYPE string OPTIONAL
        iv_recovery      TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rs_result) TYPE ty_http_result.

ENDCLASS.



CLASS zcl_einv_rcm IMPLEMENTATION.


  METHOD get_document_data.
    CLEAR:
      es_header,
      et_items,
      et_taxes,
      ev_message.
    ev_status = gc_error.
    " Read RCM document header
    SELECT *
      FROM zi_billing_inv_rcm
      WHERE companycode     = @im_bukrs
        AND billingdocument = @im_docno
        AND fiscalyear      = @im_year
      INTO TABLE @DATA(lt_headers).
    IF lt_headers IS INITIAL.
      SELECT SINGLE accountingdocumenttype
        FROM i_journalentry
        WHERE companycode        = @im_bukrs
          AND accountingdocument = @im_docno
          AND fiscalyear         = @im_year
        INTO @DATA(lv_document_type).
      IF sy-subrc <> 0.
        ev_message = |Accounting document { im_docno } not found.|.
        RETURN.
      ENDIF.
      IF lv_document_type <> 'RE'
   AND lv_document_type <> 'VI'
   AND lv_document_type <> 'RR'
   AND lv_document_type <> 'VN'.

        ev_message = |Document type { lv_document_type } is not supported.|.
        RETURN.

      ENDIF.

      SELECT * FROM zi_einv_rcm_agg
        WHERE companycode        = @im_bukrs
          AND accountingdocument = @im_docno
          AND fiscalyear         = @im_year
        INTO TABLE @DATA(lt_tax_check).
      IF lt_tax_check IS INITIAL.
        ev_message = |No RCM liability found for { im_docno }.|.
        RETURN.
      ENDIF.
      IF lines( lt_tax_check ) <> 1.
        ev_message = |Multiple RCM tax currency groups for { im_docno }.|.
        RETURN.
      ENDIF.
      DATA(ls_tax_check) = lt_tax_check[ 1 ].

      SELECT * FROM zi_einv_rcm_supplier
        WHERE companycode        = @im_bukrs
          AND accountingdocument = @im_docno
          AND fiscalyear         = @im_year
          AND companycodecurrency = @ls_tax_check-companycodecurrency
        INTO TABLE @DATA(lt_supplier_check).
      IF lines( lt_supplier_check ) <> 1.
        ev_message = |Supplier determination failed for { im_docno }.|.
        RETURN.
      ENDIF.
      DATA(ls_supplier_check) = lt_supplier_check[ 1 ].
      IF ls_supplier_check-suppliercount <> 1
         OR ls_supplier_check-supplier IS INITIAL.
        ev_message = 'Supplier is missing or not unique.'.
        RETURN.
      ENDIF.

      SELECT * FROM zi_einv_rcm_gstin
        WHERE supplier = @ls_supplier_check-supplier
        INTO TABLE @DATA(lt_gstin_check).
      IF lt_gstin_check IS INITIAL.
        ev_message = |GST registration data missing for supplier | &&
                     |{ ls_supplier_check-supplier }.|.
        RETURN.
      ENDIF.
      IF lines( lt_gstin_check ) <> 1.
        ev_message = |Multiple GST registration records for supplier | &&
                     |{ ls_supplier_check-supplier }.|.
        RETURN.
      ENDIF.
      DATA(ls_gstin_check) = lt_gstin_check[ 1 ].
      IF ls_gstin_check-isunregistered <> abap_true.
        ev_message = |Document { im_docno } excluded: supplier | &&
                     |{ ls_supplier_check-supplier } is not classified | &&
                     |as unregistered. GSTIN: | &&
                     |{ ls_gstin_check-suppliergstin }.|.
        RETURN.
      ENDIF.
      ev_message = |Document { im_docno } missing from root CDS despite | &&
                   |basic eligibility. Check remaining joins.|.
      RETURN.
    ELSEIF lines( lt_headers ) > 1.
      ev_message = |Duplicate RCM document { im_docno }. | &&
                   |Header record count: { lines( lt_headers ) }.|.
      RETURN.
    ENDIF.
    es_header = lt_headers[ 1 ].
    " Document type validation
    IF es_header-billingdocumenttype <> 'RE'
       AND es_header-billingdocumenttype <> 'VI'
       AND es_header-billingdocumenttype <> 'RR'
       AND es_header-billingdocumenttype <> 'VN'.

      ev_message = 'Invalid RCM document type.'.
      RETURN.

    ENDIF.

    " E-Invoice document classification validation
    IF es_header-einvoicedocumenttype <> 'INV'
       AND es_header-einvoicedocumenttype <> 'CRN'.

      ev_message =
        'Supplier posting direction is ambiguous. Document requires review.'.
      RETURN.

    ENDIF.
    " Supplier validation
    IF es_header-suppliercount <> 1
       OR es_header-supplier IS INITIAL.
      ev_message = 'Supplier is missing or not unique.'.
      RETURN.
    ENDIF.
    " Unregistered supplier validation
    IF es_header-isunregistered <> 'X'.
      ev_message =
        'Supplier is not classified as unregistered.'.
      RETURN.
    ENDIF.
    " Business Place validation
    IF es_header-businessplace IS INITIAL
       OR es_header-businessplacecount <> 1.
      ev_message =
        'Business Place is missing or not unique.'.
      RETURN.
    ENDIF.
    " IRN status validation
    IF es_header-irnrecordcount <> 0
       OR es_header-irnstatus1 <> 'Pending'.
      ev_message =
        'Document already contains IRN information.'.
      RETURN.
    ENDIF.
    " Historical IRN validation
    SELECT SINGLE docno
      FROM zei_invrefnum
      WHERE bukrs      = @im_bukrs
        AND docno      = @im_docno
        AND doc_year   = @im_year
        AND doc_type   = @es_header-billingdocumenttype
        AND irn_status = 'ACT'
      INTO @DATA(lv_existing_irn).
    IF sy-subrc = 0.
      ev_message =
        'An active historical IRN already exists.'.
      RETURN.
    ENDIF.
    " Read original accounting items
    SELECT *
      FROM zi_einv_rcm_item
      WHERE companycode        = @im_bukrs
        AND accountingdocument = @im_docno
        AND fiscalyear         = @im_year
      INTO TABLE @et_items.
    IF et_items IS INITIAL.
      ev_message =
        'No accounting items found.'.
      RETURN.
    ENDIF.
    " Read item-level RCM taxes
    SELECT *
      FROM zi_einv_rcm_item_tax
      WHERE companycode        = @im_bukrs
        AND accountingdocument = @im_docno
        AND fiscalyear         = @im_year
      INTO TABLE @et_taxes.
    IF et_taxes IS INITIAL.
      ev_message =
        'No RCM tax groups found.'.
      RETURN.
    ENDIF.
    " Validate reporting currency
    DATA(lv_transaction_currency) =
      et_items[ 1 ]-transactioncurrency.

    IF es_header-companycodecurrency <> 'INR'
       OR lv_transaction_currency IS INITIAL.

      ev_message =
        'RCM requires INR company code currency and valid document currency.'.
      RETURN.

    ENDIF.

    " Validate consistent accounting item currencies
    LOOP AT et_items INTO DATA(ls_currency).

      IF ls_currency-companycodecurrency <> 'INR'
         OR ls_currency-transactioncurrency <>
            lv_transaction_currency.

        ev_message =
          'Missing or inconsistent accounting item currencies.'.
        RETURN.

      ENDIF.

    ENDLOOP.

    " Validate consistent tax group currencies
    LOOP AT et_taxes INTO DATA(ls_tax_currency).

      IF ls_tax_currency-companycodecurrency <> 'INR'
         OR ls_tax_currency-transactioncurrency <>
            lv_transaction_currency.

        ev_message =
          'Tax group currency differs from accounting document currency.'.
        RETURN.

      ENDIF.

    ENDLOOP.

    " Foreign currency processing: Import of Services
    IF lv_transaction_currency <> 'INR'.

      SELECT SINGLE country
  FROM i_supplier
  WHERE supplier = @es_header-supplier
  INTO @DATA(lv_supplier_country)
  OPTIONS PRIVILEGED ACCESS.

      IF sy-subrc <> 0
         OR lv_supplier_country IS INITIAL
         OR lv_supplier_country = 'IN'.

        ev_message =
          'Foreign currency processing requires a foreign supplier.'.
        RETURN.

      ENDIF.

    ENDIF.
    " Sort accounting and tax items
    SORT et_items BY
      taxitemgroup
      taxcode
      accountingdocumentitem.
    SORT et_taxes BY
      taxitemgroup
      taxcode
      transactioncurrency.
    ev_status = gc_success.
    ev_message =
      'RCM document data extracted successfully.'.

  ENDMETHOD.


  METHOD get_recipient_gstin.
    CLEAR:
      ev_gstin,
      ev_message.
    ev_status = gc_error.
    IF im_bupla IS INITIAL.
      ev_message = 'Business Place is mandatory.'.
      RETURN.
    ENDIF.
    SELECT DISTINCT
           in_gstidentificationnumber
      FROM i_in_businessplacetaxdetail
      WHERE companycode   = @im_bukrs
        AND businessplace = @im_bupla
        AND in_gstidentificationnumber <> ''
      INTO TABLE @DATA(lt_gstin).
    IF lines( lt_gstin ) <> 1.
      ev_message =
        |GSTIN missing or ambiguous for Business Place | &&
        |{ im_bupla }.|.
      RETURN.
    ENDIF.
    ev_gstin =
      lt_gstin[ 1 ]-in_gstidentificationnumber.
    IF strlen( ev_gstin ) <> 15.
      CLEAR ev_gstin.
      ev_message =
        |Invalid GSTIN for Business Place { im_bupla }.|.
      RETURN.
    ENDIF.
    ev_status = gc_success.
    ev_message =
      'Recipient GSTIN determined successfully.'.

  ENDMETHOD.


  METHOD determine_gst_rate.
    DATA: lv_cgst_found TYPE abap_bool,
          lv_sgst_found TYPE abap_bool,
          lv_igst_found TYPE abap_bool,
          lv_rate       TYPE ty_rate.

    CLEAR: ev_cgst_rate, ev_sgst_rate, ev_igst_rate, ev_message.
    ev_status = gc_error.
    IF im_taxcode IS INITIAL OR im_tax_date IS INITIAL.
      ev_message = 'Tax code and tax determination date are mandatory.'.
      RETURN.
    ENDIF.

    SELECT vatconditiontype, accountkeyforglaccount,
           conditionrateratio, conditionrateratiounit,
           cndnrecordvaliditystartdate, cndnrecordvalidityenddate,
           taxcodeisinactive
      FROM i_taxcoderate
      WHERE country = @gc_tax_country
        AND taxcalculationprocedure = @gc_tax_procedure
        AND taxcode = @im_taxcode
        AND cndnrecordvaliditystartdate <= @im_tax_date
        AND cndnrecordvalidityenddate >= @im_tax_date
        AND accountkeyforglaccount IN ( 'JIC', 'JIS', 'JII' )
      INTO TABLE @DATA(lt_rates).

    IF lt_rates IS INITIAL.
      ev_message = |No valid GST rate for { im_taxcode } on { im_tax_date DATE = ISO }.|.
      RETURN.
    ENDIF.

    LOOP AT lt_rates INTO DATA(ls_rate).
      IF ls_rate-taxcodeisinactive IS NOT INITIAL
         OR ls_rate-conditionrateratiounit <> '%'
         OR ls_rate-conditionrateratio < 0
         OR ls_rate-conditionrateratio > 100.
        ev_message = |Invalid or inactive GST condition for { im_taxcode }.|.
        RETURN.
      ENDIF.
      lv_rate = ls_rate-conditionrateratio.
      IF lv_rate <> ls_rate-conditionrateratio.
        ev_message = |GST rate precision exceeds JSON precision for { im_taxcode }.|.
        RETURN.
      ENDIF.
      CASE ls_rate-accountkeyforglaccount.
        WHEN 'JIC'.
          IF lv_cgst_found = abap_true OR ls_rate-vatconditiontype <> 'JICG'.
            ev_message = |Ambiguous or unexpected CGST condition for { im_taxcode }.|.
            RETURN.
          ENDIF.
          ev_cgst_rate = lv_rate.
          lv_cgst_found = abap_true.
        WHEN 'JIS'.
          IF lv_sgst_found = abap_true OR ls_rate-vatconditiontype <> 'JISG'.
            ev_message = |Ambiguous or unexpected SGST condition for { im_taxcode }.|.
            RETURN.
          ENDIF.
          ev_sgst_rate = lv_rate.
          lv_sgst_found = abap_true.
        WHEN 'JII'.
          IF lv_igst_found = abap_true OR ls_rate-vatconditiontype <> 'JIIG'.
            ev_message = |Ambiguous or unexpected IGST condition for { im_taxcode }.|.
            RETURN.
          ENDIF.
          ev_igst_rate = lv_rate.
          lv_igst_found = abap_true.
      ENDCASE.
    ENDLOOP.

    IF ev_igst_rate > 0.
      IF ev_cgst_rate <> 0 OR ev_sgst_rate <> 0.
        ev_message = |Mixed GST configuration for { im_taxcode }.|.
        RETURN.
      ENDIF.
    ELSE.
      IF ev_cgst_rate <= 0 OR ev_sgst_rate <= 0
         OR ev_cgst_rate <> ev_sgst_rate.
        ev_message = |Incomplete or unequal CGST/SGST rates for { im_taxcode }.|.
        RETURN.
      ENDIF.
    ENDIF.
    ev_status = gc_success.
    ev_message = 'Configured GST rates determined successfully.'.
  ENDMETHOD.


  METHOD determine_tax.
    CLEAR:
      ev_base,
      ev_cgst,
      ev_sgst,
      ev_igst,
      ev_rate,
      ev_message.
    ev_status = gc_error.
    " Validate reporting currency
    IF is_tax-companycodecurrency <> 'INR'
       OR is_tax-transactioncurrency IS INITIAL.

      ev_message =
        'RCM tax groups require INR company code currency.'.
      RETURN.

    ENDIF.

    " Validate E-Invoice document classification
    IF im_einv_type <> 'INV'
       AND im_einv_type <> 'CRN'.

      ev_message =
        'Invalid E-Invoice document classification.'.
      RETURN.

    ENDIF.

    " Foreign currency: use SAP-posted INR amounts
    IF is_tax-transactioncurrency <> 'INR'.

      " Import of services requires IGST only
      IF is_tax-cgsttaxbase <> 0
         OR is_tax-sgsttaxbase <> 0
         OR is_tax-inputcgstamount <> 0
         OR is_tax-inputsgstamount <> 0
         OR is_tax-rcmcgstamount <> 0
         OR is_tax-rcmsgstamount <> 0
         OR is_tax-cgsttaxbasecocd <> 0
         OR is_tax-sgsttaxbasecocd <> 0
         OR is_tax-inputcgstamountcocd <> 0
         OR is_tax-inputsgstamountcocd <> 0
         OR is_tax-rcmcgstamountcocd <> 0
         OR is_tax-rcmsgstamountcocd <> 0.

        ev_message =
          'Foreign currency RCM requires IGST-only tax treatment.'.
        RETURN.

      ENDIF.

      " Validate original and INR accounting directions
      DATA(lv_document_sign) = COND i(
        WHEN im_einv_type = 'CRN'
        THEN -1
        ELSE 1
      ).

      IF is_tax-igsttaxbase * lv_document_sign <= 0
         OR is_tax-inputigstamount * lv_document_sign <= 0
         OR is_tax-rcmigstamount * lv_document_sign >= 0
         OR is_tax-igsttaxbasecocd * lv_document_sign <= 0
         OR is_tax-inputigstamountcocd * lv_document_sign <= 0
         OR is_tax-rcmigstamountcocd * lv_document_sign >= 0.

        ev_message =
          |Invalid foreign currency tax signs in group | &&
          |{ is_tax-taxitemgroup }.|.
        RETURN.

      ENDIF.

      " Use posted company code currency taxable bases
      is_tax-cgsttaxbase = is_tax-cgsttaxbasecocd.
      is_tax-sgsttaxbase = is_tax-sgsttaxbasecocd.
      is_tax-igsttaxbase = is_tax-igsttaxbasecocd.

      " Use posted company code currency input GST
      is_tax-inputcgstamount = is_tax-inputcgstamountcocd.
      is_tax-inputsgstamount = is_tax-inputsgstamountcocd.
      is_tax-inputigstamount = is_tax-inputigstamountcocd.

      " Use posted company code currency RCM liability
      is_tax-rcmcgstamount = is_tax-rcmcgstamountcocd.
      is_tax-rcmsgstamount = is_tax-rcmsgstamountcocd.
      is_tax-rcmigstamount = is_tax-rcmigstamountcocd.

    ENDIF.

    " Credit Note accounting sign validation and normalization
    IF im_einv_type = 'CRN'.

      " Credit Note must have reversed accounting signs
      IF is_tax-rcmcgstamount < 0
         OR is_tax-rcmsgstamount < 0
         OR is_tax-rcmigstamount < 0
         OR is_tax-inputcgstamount > 0
         OR is_tax-inputsgstamount > 0
         OR is_tax-inputigstamount > 0
         OR is_tax-cgsttaxbase > 0
         OR is_tax-sgsttaxbase > 0
         OR is_tax-igsttaxbase > 0.

        ev_message =
          |Invalid Credit Note accounting signs in tax group | &&
          |{ is_tax-taxitemgroup }.|.
        RETURN.

      ENDIF.

      " Normalize taxable bases
      is_tax-cgsttaxbase = - is_tax-cgsttaxbase.
      is_tax-sgsttaxbase = - is_tax-sgsttaxbase.
      is_tax-igsttaxbase = - is_tax-igsttaxbase.

      " Normalize input GST
      is_tax-inputcgstamount = - is_tax-inputcgstamount.
      is_tax-inputsgstamount = - is_tax-inputsgstamount.
      is_tax-inputigstamount = - is_tax-inputigstamount.

      " Normalize RCM liability
      is_tax-rcmcgstamount = - is_tax-rcmcgstamount.
      is_tax-rcmsgstamount = - is_tax-rcmsgstamount.
      is_tax-rcmigstamount = - is_tax-rcmigstamount.

    ENDIF.

    " Reject opposite accounting signs
    IF is_tax-rcmcgstamount > 0
       OR is_tax-rcmsgstamount > 0
       OR is_tax-rcmigstamount > 0.
      ev_message =
        |Reversal or credit posting detected in tax group | &&
        |{ is_tax-taxitemgroup }.|.
      RETURN.
    ENDIF.
    " Reject mixed IGST and CGST/SGST
    IF is_tax-rcmigstamount <> 0
       AND ( is_tax-rcmcgstamount <> 0
          OR is_tax-rcmsgstamount <> 0 ).
      ev_message =
        |Mixed GST treatment in tax group | &&
        |{ is_tax-taxitemgroup }.|.
      RETURN.
    ENDIF.
    " Interstate - IGST
    IF is_tax-rcmigstamount <> 0.
      IF is_tax-igstbaselinecount <> 1
         OR is_tax-igsttaxbase <= 0.
        ev_message =
          |Missing or ambiguous IGST taxable base in group | &&
          |{ is_tax-taxitemgroup }.|.
        RETURN.
      ENDIF.
      ev_base = is_tax-igsttaxbase.
      ev_igst = abs( is_tax-rcmigstamount ).
      " Reconcile posted input and liability
      IF abs(
           is_tax-inputigstamount - ev_igst
         ) > gc_tolerance.
        ev_message =
          |IGST input/liability mismatch in group | &&
          |{ is_tax-taxitemgroup }.|.
        RETURN.
      ENDIF.
    ELSEIF is_tax-rcmcgstamount <> 0
       AND is_tax-rcmsgstamount <> 0.
      " Intrastate - CGST and SGST
      IF is_tax-cgstbaselinecount <> 1
         OR is_tax-sgstbaselinecount <> 1
         OR is_tax-cgsttaxbase <= 0
         OR is_tax-sgsttaxbase <= 0.
        ev_message =
          |Missing or ambiguous CGST/SGST base in group | &&
          |{ is_tax-taxitemgroup }.|.
        RETURN.
      ENDIF.
      " Both tax components must have the same base
      IF abs(
           is_tax-cgsttaxbase -
           is_tax-sgsttaxbase
         ) > gc_tolerance.
        ev_message =
          |CGST and SGST taxable base mismatch in group | &&
          |{ is_tax-taxitemgroup }.|.
        RETURN.
      ENDIF.
      " Count taxable base only once
      ev_base = is_tax-cgsttaxbase.
      ev_cgst = abs( is_tax-rcmcgstamount ).
      ev_sgst = abs( is_tax-rcmsgstamount ).
      IF abs(
           is_tax-inputcgstamount - ev_cgst
         ) > gc_tolerance
         OR abs(
           is_tax-inputsgstamount - ev_sgst
         ) > gc_tolerance.
        ev_message =
          |CGST/SGST input and liability mismatch in group | &&
          |{ is_tax-taxitemgroup }.|.
        RETURN.
      ENDIF.
    ELSE.
      ev_message =
        |Incomplete or zero RCM taxes in group | &&
        |{ is_tax-taxitemgroup }.|.
      RETURN.
    ENDIF.
    IF ev_base <= 0.
      ev_message =
        'Taxable base must be positive.'.
      RETURN.
    ENDIF.
    " Posting date is provisional for local testing.
    SELECT SINGLE postingdate
      FROM i_journalentry
      WHERE companycode = @is_tax-companycode
        AND accountingdocument = @is_tax-accountingdocument
        AND fiscalyear = @is_tax-fiscalyear
      INTO @DATA(lv_tax_date).
    IF sy-subrc <> 0 OR lv_tax_date IS INITIAL.
      ev_message = |Posting date not found for { is_tax-accountingdocument }.|.
      RETURN.
    ENDIF.

    DATA: lv_cgst_rate     TYPE ty_rate,
          lv_sgst_rate     TYPE ty_rate,
          lv_igst_rate     TYPE ty_rate,
          lv_expected_cgst TYPE ty_amount,
          lv_expected_sgst TYPE ty_amount,
          lv_expected_igst TYPE ty_amount,
          lv_rate_status   TYPE c LENGTH 1,
          lv_rate_message  TYPE string.

    determine_gst_rate(
      EXPORTING
        im_taxcode = is_tax-taxcode
        im_tax_date = lv_tax_date
      IMPORTING
        ev_cgst_rate = lv_cgst_rate
        ev_sgst_rate = lv_sgst_rate
        ev_igst_rate = lv_igst_rate
        ev_status = lv_rate_status
        ev_message = lv_rate_message ).
    IF lv_rate_status <> gc_success.
      ev_message = lv_rate_message.
      RETURN.
    ENDIF.

    IF ev_igst > 0.
      IF lv_igst_rate <= 0 OR lv_cgst_rate <> 0 OR lv_sgst_rate <> 0.
        ev_message = |IGST posting differs from configuration for { is_tax-taxcode }.|.
        RETURN.
      ENDIF.
    ELSE.
      IF lv_cgst_rate <= 0 OR lv_sgst_rate <= 0 OR lv_igst_rate <> 0.
        ev_message = |CGST/SGST posting differs from configuration for { is_tax-taxcode }.|.
        RETURN.
      ENDIF.
    ENDIF.

    lv_expected_cgst = ev_base * lv_cgst_rate / 100.
    lv_expected_sgst = ev_base * lv_sgst_rate / 100.
    lv_expected_igst = ev_base * lv_igst_rate / 100.

    IF abs( lv_expected_cgst - ev_cgst ) > gc_tolerance.
      ev_message = |CGST mismatch: { is_tax-taxcode } group { is_tax-taxitemgroup }, | &&
                   |expected { lv_expected_cgst }, posted { ev_cgst }.|.
      RETURN.
    ENDIF.
    IF abs( lv_expected_sgst - ev_sgst ) > gc_tolerance.
      ev_message = |SGST mismatch: { is_tax-taxcode } group { is_tax-taxitemgroup }, | &&
                   |expected { lv_expected_sgst }, posted { ev_sgst }.|.
      RETURN.
    ENDIF.
    IF abs( lv_expected_igst - ev_igst ) > gc_tolerance.
      ev_message = |IGST mismatch: { is_tax-taxcode } group { is_tax-taxitemgroup }, | &&
                   |expected { lv_expected_igst }, posted { ev_igst }.|.
      RETURN.
    ENDIF.

    " Retain actual posted amounts; only replace the derived rate.
    ev_rate = lv_cgst_rate + lv_sgst_rate + lv_igst_rate.
    ev_status = gc_success.
    ev_message = 'Configured GST rate reconciled successfully.'.

  ENDMETHOD.


  METHOD determine_uom.
    CLEAR:
      ev_uom,
      ev_message.
    ev_status = gc_error.
    " Freight or Non-PO
    IF is_item-transactionkey = gc_freight_key
       OR is_item-purchaseorder IS INITIAL.
      ev_uom = gc_default_uom.
      ev_status = gc_success.
      RETURN.
    ENDIF.
    " PO-based UOM
    IF is_item-baseunit IS INITIAL.
      ev_message =
        'Base Unit is missing for PO-based item.'.
      RETURN.
    ENDIF.
    SELECT DISTINCT gst_uom
      FROM zei_meins
      WHERE sap_uom = @is_item-baseunit
        AND gst_uom <> ''
      INTO TABLE @DATA(lt_uom).
    IF lines( lt_uom ) <> 1.
      ev_message =
        |GST UQC mapping missing or ambiguous for | &&
        |{ is_item-baseunit }.|.
      RETURN.
    ENDIF.
    ev_uom = lt_uom[ 1 ]-gst_uom.
    ev_status = gc_success.

  ENDMETHOD.


  METHOD prepare_items.
    DATA:
      lt_prepared   TYPE ty_prepared_items,
      lt_candidates TYPE ty_items,
      ls_prepared   TYPE ty_prepared_item,
      ls_source     TYPE zi_einv_rcm_item,
      ls_item       TYPE ty_item,
      lv_base       TYPE ty_amount,
      lv_cgst       TYPE ty_amount,
      lv_sgst       TYPE ty_amount,
      lv_igst       TYPE ty_amount,
      lv_rate       TYPE ty_rate,
      lv_status     TYPE c LENGTH 1,
      lv_message    TYPE string,
      lv_uom        TYPE string,
      lv_slno       TYPE i.
    CLEAR:
      et_itemlist,
      es_values,
      ev_message.
    ev_status = gc_error.
    IF im_einv_type <> 'INV'
   AND im_einv_type <> 'CRN'.

      ev_message = 'Invalid E-Invoice document classification.'.
      RETURN.

    ENDIF.
    LOOP AT it_taxes INTO DATA(ls_tax).
      CLEAR:
        ls_prepared,
        ls_source,
        ls_item,
        lt_candidates,
        lv_base,
        lv_cgst,
        lv_sgst,
        lv_igst,
        lv_rate,
        lv_status,
        lv_message,
        lv_uom.
      " Determine taxable base and actual posted RCM
      determine_tax(
  EXPORTING
    is_tax       = ls_tax
    im_einv_type = im_einv_type
  IMPORTING
    ev_base      = lv_base
    ev_cgst      = lv_cgst
    ev_sgst      = lv_sgst
    ev_igst      = lv_igst
    ev_rate      = lv_rate
    ev_status    = lv_status
    ev_message   = lv_message
).
      IF lv_status = gc_error.
        ev_message = lv_message.
        RETURN.
      ENDIF.
      " Identify taxable source items in same tax group
      LOOP AT it_items INTO DATA(ls_account)
        WHERE taxitemgroup = ls_tax-taxitemgroup
          AND taxcode      = ls_tax-taxcode.
        " Exclude supplier and customer lines
        IF ls_account-financialaccounttype = 'K'
           OR ls_account-financialaccounttype = 'D'.
          CONTINUE.
        ENDIF.
        " Validate foreign currency accounting items
        IF ls_tax-transactioncurrency <> 'INR'.

          IF ls_account-companycodecurrency <> 'INR'
             OR ls_account-transactioncurrency <>
                ls_tax-transactioncurrency.

            ev_message =
              'Accounting item and tax group currencies differ.'.
            RETURN.

          ENDIF.

          DATA(lv_item_sign) = COND i(
            WHEN im_einv_type = 'CRN'
            THEN -1
            ELSE 1
          ).

          CASE ls_account-transactionkey.

            WHEN 'JIC' OR 'JIS' OR 'JRC' OR 'JRS'.

              IF ls_account-transactionamount <> 0
                 OR ls_account-companycodeamount <> 0
                 OR ls_account-taxbaseamount <> 0
                 OR ls_account-taxbaseamountcocd <> 0.

                ev_message =
                  'RCMIMP does not support CGST or SGST postings.'.
                RETURN.

              ENDIF.

            WHEN 'JII'.

              IF ls_account-transactionamount * lv_item_sign < 0
                 OR ls_account-companycodeamount * lv_item_sign < 0
                 OR ls_account-taxbaseamount * lv_item_sign < 0
                 OR ls_account-taxbaseamountcocd * lv_item_sign < 0.

                ev_message =
                  |Invalid import input GST signs in item | &&
                  |{ ls_account-accountingdocumentitem }.|.
                RETURN.

              ENDIF.

            WHEN 'JRI'.

              IF ls_account-transactionamount * lv_item_sign > 0
                 OR ls_account-companycodeamount * lv_item_sign > 0.

                ev_message =
                  |Invalid import RCM liability signs in item | &&
                  |{ ls_account-accountingdocumentitem }.|.
                RETURN.

              ENDIF.

          ENDCASE.

        ENDIF.
        " Validate and exclude GST tax lines
        CASE ls_account-transactionkey.

          WHEN 'JIC' OR 'JIS' OR 'JII'.

            IF im_einv_type = 'CRN'
               AND ( ls_account-transactionamount > 0
                  OR ls_account-taxbaseamount > 0 ).

              ev_message =
                |Invalid Credit Note input GST signs in item | &&
                |{ ls_account-accountingdocumentitem }.|.
              RETURN.

            ENDIF.

            CONTINUE.

          WHEN 'JRC' OR 'JRS' OR 'JRI'.

            IF im_einv_type = 'CRN'
               AND ls_account-transactionamount < 0.

              ev_message =
                |Invalid Credit Note liability sign in item | &&
                |{ ls_account-accountingdocumentitem }.|.
              RETURN.

            ENDIF.

            CONTINUE.

          WHEN 'WIT'.
            CONTINUE.

        ENDCASE.
        " Freight source item
        IF ls_account-transactionkey =
           gc_freight_key.
          APPEND ls_account TO lt_candidates.
          CONTINUE.
        ENDIF.
        " Normal PO-based invoice
        IF ls_account-purchaseorder IS NOT INITIAL
           AND ls_account-transactionkey = 'WRX'.
          APPEND ls_account TO lt_candidates.
          CONTINUE.
        ENDIF.
        " Direct FI expense item - Invoice or Credit Note
        IF ls_account-purchaseorder IS INITIAL
           AND ls_account-financialaccounttype = 'S'
           AND ls_account-transactionkey IS INITIAL
           AND ( ( im_einv_type = 'INV'
                   AND ls_account-transactionamount > 0 )
              OR ( im_einv_type = 'CRN'
                   AND ls_account-transactionamount <> 0 ) ).

          APPEND ls_account TO lt_candidates.

        ENDIF.
      ENDLOOP.
      " Initial scope requires unique item mapping
      IF lines( lt_candidates ) <> 1.
        ev_message =
          |Tax group { ls_tax-taxitemgroup } has | &&
          |{ lines( lt_candidates ) } eligible source items. | &&
          |Item allocation requires validation.|.
        RETURN.
      ENDIF.
      ls_source = lt_candidates[ 1 ].
      " Ensure foreign and local source amount signs agree
      IF ls_tax-transactioncurrency <> 'INR'.

        IF ( ls_source-transactionamount > 0
             AND ls_source-companycodeamount < 0 )
           OR
           ( ls_source-transactionamount < 0
             AND ls_source-companycodeamount > 0 ).

          ev_message =
            |Currency amount sign mismatch in item | &&
            |{ ls_source-accountingdocumentitem }.|.
          RETURN.

        ENDIF.

      ENDIF.
      " Validate Credit Note taxable source direction
      IF im_einv_type = 'CRN'
         AND ls_source-transactionamount >= 0.

        ev_message =
          |Invalid Credit Note source amount in item | &&
          |{ ls_source-accountingdocumentitem }.|.
        RETURN.

      ENDIF.
      " Populate common item values
      ls_item-assamt  = lv_base.
      ls_item-totamt  = lv_base.
      ls_item-gstrt   = lv_rate.
      ls_item-cgstamt = lv_cgst.
      ls_item-sgstamt = lv_sgst.
      ls_item-igstamt = lv_igst.
      " Freight processing takes priority
      IF ls_source-transactionkey =
         gc_freight_key.
        ls_prepared-freight = abap_true.
        ls_item-hsncd   = gc_freight_sac.
        ls_item-prddesc = 'Freight Charges'.
        ls_item-isservc = 'Y'.
        ls_item-qty     = 1.
        ls_item-unit    = gc_default_uom.
      ELSEIF ls_source-purchaseorder IS INITIAL.
        " Direct FI Non-PO invoice
        ls_item-hsncd   = ls_source-assignmentreference.
        ls_item-prddesc = ls_source-documentitemtext.
        ls_item-qty     = 1.
        ls_item-unit    = gc_default_uom.
      ELSE.
        " Normal PO-based invoice
        ls_item-hsncd =
          ls_source-standardhsnorsaccode.
        ls_item-prddesc =
          ls_source-documentitemtext.
        ls_item-qty =
          ls_source-einvoicequantity.
        " Validate and convert UOM
        determine_uom(
          EXPORTING
            is_item    = ls_source
          IMPORTING
            ev_uom     = lv_uom
            ev_status  = lv_status
            ev_message = lv_message
        ).
        IF lv_status = gc_error.
          ev_message = lv_message.
          RETURN.
        ENDIF.
        ls_item-unit = lv_uom.
      ENDIF.
      " Validate HSN/SAC format
      CONDENSE ls_item-hsncd.
      IF ls_item-hsncd IS INITIAL
         OR ls_item-hsncd CN '0123456789'.
        ev_message =
          |Invalid or missing HSN/SAC in item | &&
          |{ ls_source-accountingdocumentitem }.|.
        RETURN.
      ENDIF.
      IF strlen( ls_item-hsncd ) <> 4
         AND strlen( ls_item-hsncd ) <> 6
         AND strlen( ls_item-hsncd ) <> 8.
        ev_message =
          |Invalid HSN/SAC length: { ls_item-hsncd }.|.
        RETURN.
      ENDIF.
      " Determine goods or service classification
      IF ls_item-hsncd+0(2) = '99'.
        ls_item-isservc = 'Y'.
      ELSE.
        ls_item-isservc = 'N'.
      ENDIF.
      " Foreign currency RCM is restricted to services
      IF ls_tax-transactioncurrency <> 'INR'
         AND ls_item-isservc <> 'Y'.

        ev_message =
          |RCMIMP requires service SAC for accounting item | &&
          |{ ls_source-accountingdocumentitem }.|.
        RETURN.

      ENDIF.
      " Quantity validation
      IF ls_item-qty <= 0.
        ev_message =
          |Invalid quantity in accounting item | &&
          |{ ls_source-accountingdocumentitem }.|.
        RETURN.
      ENDIF.
      " Description fallback for local testing
      IF ls_item-prddesc IS INITIAL.
        ls_item-prddesc =
          |HSN/SAC { ls_item-hsncd }|.
      ENDIF.
      " Calculate item price and total
      ls_item-unitprice =
        ls_item-assamt / ls_item-qty.
      ls_item-totitemval =
          ls_item-assamt
        + ls_item-cgstamt
        + ls_item-sgstamt
        + ls_item-igstamt.
      " Prepare item for consolidation
      ls_prepared-item = ls_item.
      ls_prepared-taxcode = ls_tax-taxcode.
      ls_prepared-businessplace =
        ls_source-businessplace.
      APPEND ls_prepared TO lt_prepared.
    ENDLOOP.
    IF lt_prepared IS INITIAL.
      ev_message = 'No valid RCM invoice items found.'.
      RETURN.
    ENDIF.
    " Freight consolidation intentionally disabled.
    " Preserve every uniquely mapped FR1 accounting item.
    " Populate final item list
    LOOP AT lt_prepared INTO ls_prepared.
      lv_slno = lv_slno + 1.
      ls_prepared-item-slno = |{ lv_slno }|.
      APPEND ls_prepared-item TO et_itemlist.
    ENDLOOP.
    " Calculate document totals
    es_values = calculate_totals(
      it_itemlist = et_itemlist
    ).
    ev_status = gc_success.
    ev_message = 'RCM items prepared successfully.'.

  ENDMETHOD.


  METHOD consolidate_freight.
    DATA:
      lt_result TYPE ty_prepared_items,
      lv_found  TYPE abap_bool.
    LOOP AT ct_items INTO DATA(ls_item).
      CLEAR lv_found.
      IF ls_item-freight = abap_false.
        APPEND ls_item TO lt_result.
        CONTINUE.
      ENDIF.
      LOOP AT lt_result ASSIGNING FIELD-SYMBOL(<ls_freight>)
        WHERE freight       = abap_true
          AND taxcode       = ls_item-taxcode
          AND businessplace = ls_item-businessplace.
        IF <ls_freight>-item-hsncd <>
           ls_item-item-hsncd
           OR <ls_freight>-item-gstrt <>
              ls_item-item-gstrt.
          CONTINUE.
        ENDIF.
        IF ( <ls_freight>-item-igstamt IS INITIAL
             AND ls_item-item-igstamt IS NOT INITIAL )
           OR
           ( <ls_freight>-item-igstamt IS NOT INITIAL
             AND ls_item-item-igstamt IS INITIAL ).
          CONTINUE.
        ENDIF.
        <ls_freight>-item-assamt +=
          ls_item-item-assamt.
        <ls_freight>-item-cgstamt +=
          ls_item-item-cgstamt.
        <ls_freight>-item-sgstamt +=
          ls_item-item-sgstamt.
        <ls_freight>-item-igstamt +=
          ls_item-item-igstamt.
        <ls_freight>-item-qty = 1.
        <ls_freight>-item-unit =
          gc_default_uom.
        <ls_freight>-item-totamt =
          <ls_freight>-item-assamt.
        <ls_freight>-item-unitprice =
          <ls_freight>-item-assamt.
        <ls_freight>-item-totitemval =
            <ls_freight>-item-assamt
          + <ls_freight>-item-cgstamt
          + <ls_freight>-item-sgstamt
          + <ls_freight>-item-igstamt.
        lv_found = abap_true.
        EXIT.
      ENDLOOP.
      IF lv_found = abap_false.
        APPEND ls_item TO lt_result.
      ENDIF.
    ENDLOOP.
    ct_items = lt_result.

  ENDMETHOD.


  METHOD calculate_totals.
    CLEAR rs_values.
    LOOP AT it_itemlist INTO DATA(ls_item).
      rs_values-assval =
        rs_values-assval + ls_item-assamt.
      rs_values-cgstval =
        rs_values-cgstval + ls_item-cgstamt.
      rs_values-sgstval =
        rs_values-sgstval + ls_item-sgstamt.
      rs_values-igstval =
        rs_values-igstval + ls_item-igstamt.
      rs_values-discount =
        rs_values-discount + ls_item-discount.
      rs_values-totinvval =
        rs_values-totinvval + ls_item-totitemval.
    ENDLOOP.

  ENDMETHOD.


  METHOD serialize_json.
    DATA lt_mapping TYPE /ui2/cl_json=>name_mappings.
    lt_mapping = VALUE #(
      ( abap = 'ITEMLIST' json = 'ItemList' )
      ( abap = 'VALDTLS'  json = 'ValDtls' )
      ( abap = 'SLNO'      json = 'SlNo' )
      ( abap = 'PRDDESC'   json = 'PrdDesc' )
      ( abap = 'ISSERVC'   json = 'IsServc' )
      ( abap = 'HSNCD'     json = 'HsnCd' )
      ( abap = 'QTY'       json = 'Qty' )
      ( abap = 'UNIT'      json = 'Unit' )
      ( abap = 'UNITPRICE' json = 'UnitPrice' )
      ( abap = 'TOTAMT'    json = 'TotAmt' )
      ( abap = 'DISCOUNT'  json = 'Discount' )
      ( abap = 'ASSAMT'    json = 'AssAmt' )
      ( abap = 'GSTRT'     json = 'GstRt' )
      ( abap = 'IGSTAMT'   json = 'IgstAmt' )
      ( abap = 'CGSTAMT'   json = 'CgstAmt' )
      ( abap = 'SGSTAMT'   json = 'SgstAmt' )
      ( abap = 'CESRT'     json = 'CesRt' )
      ( abap = 'CESAMT'    json = 'CesAmt' )
      ( abap = 'CESNONADVLAMT'
        json = 'CesNonAdvlAmt' )
      ( abap = 'STATECESRT'
        json = 'StateCesRt' )
      ( abap = 'STATECESAMT'
        json = 'StateCesAmt' )
      ( abap = 'STATECESNONADVLAMT'
        json = 'StateCesNonAdvlAmt' )
      ( abap = 'OTHCHRG'    json = 'OthChrg' )
      ( abap = 'TOTITEMVAL' json = 'TotItemVal' )
      ( abap = 'ASSVAL'    json = 'AssVal' )
      ( abap = 'CGSTVAL'   json = 'CgstVal' )
      ( abap = 'SGSTVAL'   json = 'SgstVal' )
      ( abap = 'IGSTVAL'   json = 'IgstVal' )
      ( abap = 'CESVAL'    json = 'CesVal' )
      ( abap = 'STCESVAL'  json = 'StCesVal' )
      ( abap = 'RNDOFFAMT' json = 'RndOffAmt' )
      ( abap = 'TOTINVVAL' json = 'TotInvVal' )
    ).
    rv_json = /ui2/cl_json=>serialize(
      data          = is_payload
      compress      = abap_false
      pretty_name   =
        /ui2/cl_json=>pretty_mode-camel_case
      name_mappings = lt_mapping
    ).

  ENDMETHOD.


  METHOD create_item_json.
    DATA:
      ls_header  TYPE ty_header,
      lt_items   TYPE ty_items,
      lt_taxes   TYPE ty_taxes,
      ls_payload TYPE ty_payload,
      lv_gstin   TYPE string.
    CLEAR:
      ev_json,
      ev_message.
    ev_status = gc_error.
    " Extract document data
    get_document_data(
      EXPORTING
        im_bukrs   = im_bukrs
        im_docno   = im_docno
        im_year    = im_year
      IMPORTING
        es_header  = ls_header
        et_items   = lt_items
        et_taxes   = lt_taxes
        ev_status  = ev_status
        ev_message = ev_message
    ).
    IF ev_status = gc_error.
      RETURN.
    ENDIF.
    " Validate recipient GSTIN
    get_recipient_gstin(
      EXPORTING
        im_bukrs = im_bukrs
        im_bupla = ls_header-businessplace
      IMPORTING
        ev_gstin   = lv_gstin
        ev_status  = ev_status
        ev_message = ev_message
    ).
    IF ev_status = gc_error.
      RETURN.
    ENDIF.
    " Generate actual RCM items
    prepare_items(
      EXPORTING
        it_items = lt_items
        it_taxes = lt_taxes
        im_einv_type = ls_header-einvoicedocumenttype
      IMPORTING
        et_itemlist = ls_payload-itemlist
        es_values   = ls_payload-valdtls
        ev_status   = ev_status
        ev_message  = ev_message
    ).
    IF ev_status = gc_error.
      RETURN.
    ENDIF.
    " Determine expected RCM liability direction
    DATA(lv_rcm_sign) = COND i(
      WHEN ls_header-einvoicedocumenttype = 'CRN'
      THEN 1
      ELSE -1
    ).

    " Validate original header tax signs
    IF ls_header-rcmcgstamount * lv_rcm_sign < 0
       OR ls_header-rcmsgstamount * lv_rcm_sign < 0
       OR ls_header-rcmigstamount * lv_rcm_sign < 0.

      ev_status = gc_error.
      ev_message =
        'Header GST signs do not match E-Invoice classification.'.
      RETURN.

    ENDIF.

    " Reconcile normalized header GST with JSON totals
    IF abs(
         ls_header-rcmcgstamount * lv_rcm_sign -
         ls_payload-valdtls-cgstval
       ) > gc_tolerance
       OR abs(
         ls_header-rcmsgstamount * lv_rcm_sign -
         ls_payload-valdtls-sgstval
       ) > gc_tolerance
       OR abs(
         ls_header-rcmigstamount * lv_rcm_sign -
         ls_payload-valdtls-igstval
       ) > gc_tolerance.

      ev_status = gc_error.
      ev_message =
        'Item GST totals do not reconcile with document totals.'.
      RETURN.

    ENDIF.
    " Generate JSON
    ev_json = serialize_json(
      is_payload = ls_payload
    ).
    ev_status = gc_success.
    ev_message =
      'RCM item-level JSON generated successfully.'.

  ENDMETHOD.


  METHOD determine_state_code.
    CLEAR: ev_state, ev_message.
    ev_status = gc_error.
    IF im_region IS INITIAL.
      ev_message = 'SAP region is missing.' .
      RETURN.
    ENDIF.

    SELECT DISTINCT statecode
      FROM zei_state
      WHERE regio = @im_region
        AND statecode <> ''
      INTO TABLE @DATA(lt_states).

    IF lines( lt_states ) <> 1.
      ev_message = |GST state code missing or ambiguous for region { im_region }.|.
      RETURN.
    ENDIF.

    ev_state = lt_states[ 1 ]-statecode.
    CONDENSE ev_state.
    IF strlen( ev_state ) = 1 AND ev_state CO '123456789'.
      ev_state = |0{ ev_state }|.
    ENDIF.
    IF strlen( ev_state ) <> 2 OR ev_state CN '0123456789'
       OR ev_state = '00'.
      CLEAR ev_state.
      ev_message = |Invalid GST state mapping for region { im_region }.|.
      RETURN.
    ENDIF.
    ev_status = gc_success.
  ENDMETHOD.


  METHOD validate_party_address.
    CLEAR: ev_pin, ev_message.
    ev_status = gc_error.
    IF im_name IS INITIAL OR im_street IS INITIAL OR im_city IS INITIAL.
      ev_message = 'Name, street and city are required for domestic preview.'.
      RETURN.
    ENDIF.
    " Do not silently truncate the address. Extended address handling is pending.
    IF strlen( im_street ) > 100 OR strlen( im_name ) > 100.
      ev_message = 'Name/address exceeds preview field length; review mapping.'.
      RETURN.
    ENDIF.
    DATA(lv_pin) = im_postal_code.
    CONDENSE lv_pin.
    IF strlen( lv_pin ) <> 6 OR lv_pin CN '0123456789'.
      ev_message = 'Domestic postal code must contain six digits.'.
      RETURN.
    ENDIF.
    IF lv_pin+0(1) = '0'.
      ev_message = 'Domestic postal code cannot start with zero.'.
      RETURN.
    ENDIF.
    ev_pin = CONV i( lv_pin ).
    ev_status = gc_success.
  ENDMETHOD.


  METHOD get_seller_details.

    CLEAR:
      es_seller,
      ev_origin_country,
      ev_message.

    ev_status = gc_error.


    "==================================================
    " STEP 01 - Validate payable supplier
    "==================================================

    IF is_header-suppliercount <> 1
       OR is_header-supplier IS INITIAL
       OR is_header-isunregistered <> abap_true.

      ev_message =
        'Unique unregistered payable supplier required.'.

      RETURN.

    ENDIF.


    IF is_header-suppliergstin IS NOT INITIAL
       AND is_header-suppliergstin <> 'URP'.

      ev_message =
        'Supplier is not eligible for RCM self-invoice.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Read supplier master
    "==================================================

    SELECT
      suppliername,
      addressid,
      country,
      region,
      streetname,
      cityname,
      postalcode

      FROM i_supplier

      WHERE supplier = @is_header-supplier

      INTO TABLE @DATA(lt_supplier).


    IF lines( lt_supplier ) <> 1.

      ev_message =
        'Supplier master is missing or ambiguous.'.

      RETURN.

    ENDIF.


    DATA(ls_supplier) = lt_supplier[ 1 ].


    "==================================================
    " STEP 03 - Validate supplier country
    "==================================================

    DATA(lv_country) =
      CONV string( ls_supplier-country ).

    CONDENSE lv_country.

    TRANSLATE lv_country TO UPPER CASE.


    IF strlen( lv_country ) <> 2
       OR lv_country CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.

      ev_message =
        'Valid supplier country code is required.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 04 - Common seller details
    "
    " Applicable to both RCMDOM and RCMIMP
    "==================================================

    es_seller-gstin = 'URP'.

    es_seller-lglnm = ls_supplier-suppliername.

    es_seller-loc = ls_supplier-cityname.


    "Default address from supplier master

    es_seller-addr1 = ls_supplier-streetname.


    "==================================================
    " STEP 05 - Read Street 2 from BP address
    "
    " Priority 1 : StreetPrefixName1 (Street 2)
    " Priority 2 : StreetName
    "
    " Common for domestic and foreign suppliers
    "==================================================

    IF ls_supplier-addressid IS NOT INITIAL.


      SELECT streetprefixname1

        FROM i_organizationaddress
          WITH PRIVILEGED ACCESS

        WHERE addressid = @ls_supplier-addressid

          AND addresspersonid = ''

          AND addressrepresentationcode = ''

        INTO TABLE @DATA(lt_seller_address).


      IF lines( lt_seller_address ) > 1.

        ev_message =
          |Address is ambiguous for supplier | &&
          |{ is_header-supplier }.|.

        RETURN.

      ENDIF.


      IF lines( lt_seller_address ) = 1.


        DATA(lv_street2) =
          CONV string(
            lt_seller_address[ 1 ]-streetprefixname1
          ).


        CONDENSE lv_street2.


        IF lv_street2 IS NOT INITIAL.

          es_seller-addr1 = lv_street2.

        ENDIF.


      ENDIF.


    ENDIF.


    CONDENSE:
      es_seller-lglnm,
      es_seller-addr1,
      es_seller-loc.


    "==================================================
    " STEP 06 - Domestic supplier: RCMDOM
    "==================================================

    IF lv_country = 'IN'.


      "Validate domestic supplier name/address/PIN

      validate_party_address(

        EXPORTING

          im_name = es_seller-lglnm

          im_street = es_seller-addr1

          im_city = es_seller-loc

          im_postal_code =
            CONV string( ls_supplier-postalcode )

        IMPORTING

          ev_pin = es_seller-pin

          ev_status = ev_status

          ev_message = ev_message

      ).


      IF ev_status <> gc_success.

        RETURN.

      ENDIF.


      "Determine Indian GST state code

      determine_state_code(

        EXPORTING

          im_region = ls_supplier-region

        IMPORTING

          ev_state = es_seller-stcd

          ev_status = ev_status

          ev_message = ev_message

      ).


      RETURN.


    ENDIF.


    "==================================================
    " STEP 07 - Foreign supplier: RCMIMP
    "
    " Validate supplier details individually
    "==================================================

    IF es_seller-lglnm IS INITIAL.

      ev_message =
        |Foreign supplier { is_header-supplier }: | &&
        |Name is missing.|.

      RETURN.

    ENDIF.


    IF es_seller-addr1 IS INITIAL.

      ev_message =
        |Foreign supplier { is_header-supplier }: | &&
        |Street and Street 2 are missing.|.

      RETURN.

    ENDIF.


    IF es_seller-loc IS INITIAL.

      ev_message =
        |Foreign supplier { is_header-supplier }: | &&
        |City is missing.|.

      RETURN.

    ENDIF.


    "Validate name and address length

    IF strlen( es_seller-lglnm ) > 100

       OR strlen( es_seller-addr1 ) > 100.

      ev_message =
        'Foreign supplier name/address exceeds field length.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 08 - Foreign supplier GST attributes
    "
    " No Indian postal code validation.
    " No Indian region/state mapping.
    "==================================================

    es_seller-stcd = '96'.

    CLEAR es_seller-pin.


    "Country of origin for RCMIMP preview

    ev_origin_country = lv_country.


    "==================================================
    " STEP 09 - Successful seller determination
    "==================================================

    ev_status = gc_success.

    CLEAR ev_message.


  ENDMETHOD.


  METHOD get_buyer_details.
    CLEAR: es_buyer, ev_message.
    ev_status = gc_error.

    " First check the ordinary business-place read with the active DCL.
    SELECT companycode, businessplace, addressid
      FROM zi_einv_rcm_bp_addr
      WHERE companycode = @is_header-companycode
        AND businessplace = @is_header-businessplace
      INTO TABLE @DATA(lt_places).
    IF lines( lt_places ) <> 1.
      ev_message = 'Business place is missing, ambiguous or not authorized.'.
      RETURN.
    ENDIF.
    DATA(ls_place) = lt_places[ 1 ].
    IF ls_place-addressid IS INITIAL.
      ev_message = 'Authorized business place has no address ID.'.
      RETURN.
    ENDIF.

    " Scoped privileged read: only address from authorized business place.
    SELECT addresseename1, addresseename2, addresseename3, addresseename4,
           housenumber, streetname, streetprefixname1, streetprefixname2,
           streetsuffixname1, streetsuffixname2, districtname,
           cityname, postalcode, country, region
      FROM i_organizationaddress WITH PRIVILEGED ACCESS
      WHERE addressid = @ls_place-addressid
        AND addresspersonid = ''
        AND addressrepresentationcode = ''
      INTO TABLE @DATA(lt_addresses).
    IF lines( lt_addresses ) <> 1.
      ev_message = |Address { ls_place-addressid } missing or ambiguous.|.
      RETURN.
    ENDIF.
    DATA(ls_address) = lt_addresses[ 1 ].
    IF ls_address-country <> 'IN'.
      ev_message = 'Domestic buyer address must have country IN.'.
      RETURN.
    ENDIF.

    " Current organization name is a preview candidate, not legal-name proof.
    CONCATENATE ls_address-addresseename1 ls_address-addresseename2
                ls_address-addresseename3 ls_address-addresseename4
      INTO es_buyer-lglnm SEPARATED BY space.
    CONCATENATE ls_address-housenumber ls_address-streetprefixname1
                ls_address-streetprefixname2 ls_address-streetname
                ls_address-streetsuffixname1 ls_address-streetsuffixname2
                ls_address-districtname
      INTO es_buyer-addr1 SEPARATED BY space.
    es_buyer-loc = ls_address-cityname.
    CONDENSE: es_buyer-lglnm, es_buyer-addr1, es_buyer-loc.

    validate_party_address(
      EXPORTING im_name = es_buyer-lglnm
                im_street = es_buyer-addr1
                im_city = es_buyer-loc
                im_postal_code = CONV string( ls_address-postalcode )
      IMPORTING ev_pin = es_buyer-pin
                ev_status = ev_status
                ev_message = ev_message ).
    IF ev_status <> gc_success.
      RETURN.
    ENDIF.
    determine_state_code(
      EXPORTING im_region = CONV #( ls_address-region )
      IMPORTING ev_state = es_buyer-stcd
                ev_status = ev_status
                ev_message = ev_message ).
    IF ev_status <> gc_success.
      RETURN.
    ENDIF.
    get_recipient_gstin(
      EXPORTING im_bukrs = ls_place-companycode
                im_bupla = ls_place-businessplace
      IMPORTING ev_gstin = es_buyer-gstin
                ev_status = ev_status
                ev_message = ev_message ).
    IF ev_status <> gc_success.
      RETURN.
    ENDIF.
    " Business rule for the supported domestic RCM scope:
    " POS is the state prefix of the posted business place's GSTIN.
    " Never take the first two characters of the business place ID itself.
    IF strlen( es_buyer-gstin ) <> 15.
      ev_status = gc_error.
      ev_message = 'Invalid recipient GSTIN length.'.
      RETURN.
    ENDIF.
    es_buyer-pos = es_buyer-gstin+0(2).
    IF es_buyer-pos CN '0123456789'
       OR es_buyer-pos = '00' OR es_buyer-pos = '96'.
      ev_status = gc_error.
      ev_message = 'Invalid domestic GSTIN state prefix for place of supply.'.
      RETURN.
    ENDIF.
    IF es_buyer-pos <> es_buyer-stcd.
      ev_status = gc_error.
      ev_message = 'Buyer GSTIN state prefix differs from address state mapping.'.
      RETURN.
    ENDIF.
    ev_status = gc_success.
    CLEAR ev_message.
  ENDMETHOD.


  METHOD prepare_tran_details.

    CLEAR:
      es_tran,
      ev_message.

    ev_status = gc_error.


    "==================================================
    " STEP 01 - Common validation
    "==================================================

    IF is_seller-gstin <> 'URP'
       OR it_items IS INITIAL.

      ev_message =
        'RCM requires unregistered seller and taxable items.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Import of services
    "==================================================

    IF im_origin_country IS NOT INITIAL.


      IF strlen( im_origin_country ) <> 2

         OR im_origin_country = 'IN'

         OR im_origin_country
              CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'

         OR is_seller-stcd <> '96'.

        ev_message =
          'Invalid foreign supplier country/state.'.

        RETURN.

      ENDIF.


      LOOP AT it_items INTO DATA(ls_import_item).


        "Only services qualify for RCMIMP

        IF ls_import_item-isservc <> 'Y'

           OR ls_import_item-hsncd NP '99*'.

          ev_message =
            |Item { ls_import_item-slno }: | &&
            |RCMIMP requires service SAC starting 99.|.

          RETURN.

        ENDIF.


        "Import of services requires IGST treatment

        IF ls_import_item-cgstamt <> 0

           OR ls_import_item-sgstamt <> 0

           OR ls_import_item-igstamt <= 0.

          ev_message =
            |Item { ls_import_item-slno }: | &&
            |RCMIMP requires IGST only.|.

          RETURN.

        ENDIF.


      ENDLOOP.


      es_tran-suptyp = 'RCMIMP'.


    ELSE.


      "================================================
      " STEP 03 - Domestic RCM
      "
      " Preserve existing tested GST validation
      "================================================

      IF is_seller-stcd IS INITIAL

         OR is_seller-stcd = '96'.

        ev_message =
          'Invalid domestic supplier state code.'.

        RETURN.

      ENDIF.


      LOOP AT it_items INTO DATA(ls_item).


        IF is_seller-stcd = is_buyer-pos.


          "Intrastate supply

          IF ls_item-igstamt <> 0

             OR ls_item-cgstamt <= 0

             OR ls_item-sgstamt <= 0.

            ev_message =
              |Item { ls_item-slno }: | &&
              |Intrastate POS/tax mismatch.|.

            RETURN.

          ENDIF.


        ELSE.


          "Interstate supply

          IF ls_item-cgstamt <> 0

             OR ls_item-sgstamt <> 0

             OR ls_item-igstamt <= 0.

            ev_message =
              |Item { ls_item-slno }: | &&
              |Interstate POS/tax mismatch.|.

            RETURN.

          ENDIF.


        ENDIF.


      ENDLOOP.


      es_tran-suptyp = 'RCMDOM'.


    ENDIF.


    "==================================================
    " STEP 04 - Common transaction details
    "==================================================

    es_tran-taxsch = 'GST'.

    es_tran-regrev = 'Y'.

    es_tran-igstonintra = 'N'.


    ev_status = gc_success.

  ENDMETHOD.


  METHOD prepare_doc_details.
    CLEAR: es_doc, ev_message.
    ev_status = gc_error.

    DATA(lv_docno) = CONV string( im_docno ).
    DATA(lv_bukrs) = CONV string( im_bukrs ).
    DATA(lv_year)  = CONV string( im_year ).

    " Proposed local preview number: document + company code + FY (YY).
    " The full original document key is retained for SAP reads.
    IF strlen( lv_docno ) <> 10
       OR lv_docno CN '0123456789'.
      ev_message = 'Expected a 10-digit SAP accounting document number.'.
      RETURN.
    ENDIF.
    IF strlen( lv_bukrs ) <> 4
       OR lv_bukrs CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'.
      ev_message = 'Expected a 4-character uppercase alphanumeric company code.'.
      RETURN.
    ENDIF.
    IF strlen( lv_year ) <> 4 OR lv_year CN '0123456789'.
      ev_message = 'Expected a four-digit SAP fiscal year.'.
      RETURN.
    ENDIF.
    IF lv_year+0(2) <> '20'.
      ev_message = 'Two-digit fiscal year preview supports years 2000-2099 only.'.
      RETURN.
    ENDIF.

    " IRP document numbers must not start with zero.
    " Only leading zeros are removed; the full SAP key remains unchanged.
    SHIFT lv_docno LEFT DELETING LEADING '0'.
    IF lv_docno IS INITIAL.
      ev_message = 'Accounting document number cannot be zero.'.
      RETURN.
    ENDIF.

    IF im_date IS INITIAL.
      ev_message = 'Accounting document posting date is missing.'.
      RETURN.
    ENDIF.

    " Validate E-Invoice document classification
    IF im_einv_type <> 'INV'
       AND im_einv_type <> 'CRN'.

      ev_message = 'Invalid E-Invoice document classification.'.
      RETURN.

    ENDIF.

    es_doc-typ = im_einv_type.

    es_doc-no  = |{ lv_docno }{ lv_bukrs }{ lv_year+2(2) }|.
    es_doc-dt  = |{ im_date+6(2) }/{ im_date+4(2) }/{ im_date+0(4) }|.

    " Defensive schema-length check. Do not truncate the generated number.
    IF strlen( es_doc-no ) > 16.
      CLEAR es_doc.
      ev_message = 'Generated preview invoice number exceeds 16 characters.'.
      RETURN.
    ENDIF.

    ev_status = gc_success.
  ENDMETHOD.


  METHOD create_full_json_preview.

    DATA:

      ls_header         TYPE ty_header,

      lt_items          TYPE ty_items,

      lt_taxes          TYPE ty_taxes,

      ls_payload        TYPE ty_full_payload,

      lv_origin_country TYPE string,

      lv_status         TYPE c LENGTH 1.


    CLEAR:
      ev_json,
      ev_message.

    ev_status = gc_error.


    "==================================================
    " STEP 01 - Schema version
    "==================================================

    ls_payload-version = gc_schema_version.


    "==================================================
    " STEP 02 - Read RCM accounting document
    "==================================================

    get_document_data(

      EXPORTING

        im_bukrs = im_bukrs

        im_docno = im_docno

        im_year = im_year

      IMPORTING

        es_header = ls_header

        et_items = lt_items

        et_taxes = lt_taxes

        ev_status = lv_status

        ev_message = ev_message

    ).


    IF lv_status <> gc_success.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 03 - Recipient details
    "==================================================

    get_buyer_details(

      EXPORTING

        is_header = ls_header

      IMPORTING

        es_buyer = ls_payload-buyerdtls

        ev_status = lv_status

        ev_message = ev_message

    ).


    IF lv_status <> gc_success.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 04 - Supplier details and origin country
    "
    " Initial country = Domestic supplier
    " Foreign country = RCMIMP candidate
    "==================================================

    get_seller_details(

      EXPORTING

        is_header = ls_header

      IMPORTING

        es_seller = ls_payload-sellerdtls

        ev_origin_country = lv_origin_country

        ev_status = lv_status

        ev_message = ev_message

    ).


    IF lv_status <> gc_success.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Self-invoice document details
    "==================================================

    prepare_doc_details(
  EXPORTING
    im_docno     = im_docno
    im_bukrs     = im_bukrs
    im_year      = im_year
    im_date      = ls_header-postingdate
    im_einv_type = ls_header-einvoicedocumenttype
  IMPORTING
    es_doc       = ls_payload-docdtls
    ev_status    = lv_status
    ev_message   = ev_message
).


    IF lv_status <> gc_success.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 06 - Generate existing taxable items
    "
    " Reuse configured GST rate determination.
    " Reuse existing PO/Non-PO/FR1 logic.
    "==================================================

    prepare_items(

      EXPORTING

        it_items = lt_items

        it_taxes = lt_taxes

                im_einv_type = ls_header-einvoicedocumenttype

      IMPORTING

        et_itemlist = ls_payload-itemlist

        es_values = ls_payload-valdtls

        ev_status = lv_status

        ev_message = ev_message

    ).


    IF lv_status <> gc_success.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 07 - Reconcile with posted RCM taxes
    "==================================================

    " Determine expected RCM liability direction
    DATA(lv_rcm_sign) = COND i(
      WHEN ls_header-einvoicedocumenttype = 'CRN'
      THEN 1
      ELSE -1
    ).

    " Validate original header tax signs
    IF ls_header-rcmcgstamount * lv_rcm_sign < 0
       OR ls_header-rcmsgstamount * lv_rcm_sign < 0
       OR ls_header-rcmigstamount * lv_rcm_sign < 0.

      ev_status = gc_error.
      ev_message =
        'Header GST signs do not match E-Invoice classification.'.
      RETURN.

    ENDIF.

    " Reconcile normalized header GST with JSON totals
    IF abs(
         ls_header-rcmcgstamount * lv_rcm_sign -
         ls_payload-valdtls-cgstval
       ) > gc_tolerance
       OR abs(
         ls_header-rcmsgstamount * lv_rcm_sign -
         ls_payload-valdtls-sgstval
       ) > gc_tolerance
       OR abs(
         ls_header-rcmigstamount * lv_rcm_sign -
         ls_payload-valdtls-igstval
       ) > gc_tolerance.

      ev_status = gc_error.
      ev_message =
        'Item GST totals do not reconcile with document totals.'.
      RETURN.

    ENDIF.

    "==================================================
    " STEP 08 - Determine supply type
    "
    " RCMDOM = Domestic
    " RCMIMP = Import of services
    "==================================================

    prepare_tran_details(

      EXPORTING

        is_seller = ls_payload-sellerdtls

        is_buyer = ls_payload-buyerdtls

        it_items = ls_payload-itemlist

        im_origin_country = lv_origin_country

      IMPORTING

        es_tran = ls_payload-trandtls

        ev_status = lv_status

        ev_message = ev_message

    ).


    IF lv_status <> gc_success.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 09 - Serialize supply-specific JSON
    "==================================================

    ev_json = serialize_full_json(

      is_payload = ls_payload

      im_origin_country = lv_origin_country

    ).


    IF ev_json IS INITIAL.

      ev_message =
        'RCM JSON serialization failed.'.

      RETURN.

    ENDIF.


    ev_status = gc_success.


    ev_message =
      |{ ls_payload-trandtls-suptyp } JSON preview generated.|.


    "No database INSERT
    "No database UPDATE
    "No COMMIT
    "No HTTP execution

  ENDMETHOD.


  METHOD serialize_full_json.

    "==================================================
    " Local RCMIMP item structure
    "
    " Reuse all existing item fields and add OrgCntry.
    "==================================================

    TYPES BEGIN OF ty_import_item.

    INCLUDE TYPE ty_item.

    TYPES:
      orgcntry TYPE string,
      END OF ty_import_item.


    TYPES ty_import_items
      TYPE STANDARD TABLE OF ty_import_item
      WITH EMPTY KEY.


    "==================================================
    " Foreign seller structure
    "
    "==================================================

    TYPES:

      BEGIN OF ty_import_seller,

        gstin TYPE string,
        lglnm TYPE string,
        addr1 TYPE string,
        loc   TYPE string,
        pin   TYPE i,
        stcd  TYPE string,

      END OF ty_import_seller,


      BEGIN OF ty_import_payload,

        version    TYPE string,

        trandtls   TYPE ty_trandtls,

        docdtls    TYPE ty_docdtls,

        sellerdtls TYPE ty_import_seller,

        buyerdtls  TYPE ty_buyerdtls,

        itemlist   TYPE ty_import_items,

        valdtls    TYPE ty_values,

      END OF ty_import_payload.


    DATA:

      lt_mapping TYPE /ui2/cl_json=>name_mappings,

      ls_import  TYPE ty_import_payload.


    CLEAR rv_json.


    "==================================================
    " Common JSON field mapping
    "==================================================

    lt_mapping = VALUE #(

      ( abap = 'VERSION'
        json = 'Version' )

      ( abap = 'TRANDTLS'
        json = 'TranDtls' )

      ( abap = 'DOCDTLS'
        json = 'DocDtls' )

      ( abap = 'SELLERDTLS'
        json = 'SellerDtls' )

      ( abap = 'BUYERDTLS'
        json = 'BuyerDtls' )

      ( abap = 'TAXSCH'
        json = 'TaxSch' )

      ( abap = 'SUPTYP'
        json = 'SupTyp' )

      ( abap = 'REGREV'
        json = 'RegRev' )

      ( abap = 'IGSTONINTRA'
        json = 'IgstOnIntra' )

      ( abap = 'TYP'
        json = 'Typ' )

      ( abap = 'NO'
        json = 'No' )

      ( abap = 'DT'
        json = 'Dt' )

      ( abap = 'GSTIN'
        json = 'Gstin' )

      ( abap = 'LGLNM'
        json = 'LglNm' )

      ( abap = 'ADDR1'
        json = 'Addr1' )

      ( abap = 'LOC'
        json = 'Loc' )

      ( abap = 'PIN'
        json = 'Pin' )

      ( abap = 'STCD'
        json = 'Stcd' )

      ( abap = 'POS'
        json = 'Pos' )

      ( abap = 'ITEMLIST'
        json = 'ItemList' )

      ( abap = 'VALDTLS'
        json = 'ValDtls' )

      ( abap = 'SLNO'
        json = 'SlNo' )

      ( abap = 'PRDDESC'
        json = 'PrdDesc' )

      ( abap = 'ISSERVC'
        json = 'IsServc' )

      ( abap = 'HSNCD'
        json = 'HsnCd' )

      ( abap = 'ORGCNTRY'
        json = 'OrgCntry' )

      ( abap = 'QTY'
        json = 'Qty' )

      ( abap = 'UNIT'
        json = 'Unit' )

      ( abap = 'UNITPRICE'
        json = 'UnitPrice' )

      ( abap = 'TOTAMT'
        json = 'TotAmt' )

      ( abap = 'DISCOUNT'
        json = 'Discount' )

      ( abap = 'ASSAMT'
        json = 'AssAmt' )

      ( abap = 'GSTRT'
        json = 'GstRt' )

      ( abap = 'IGSTAMT'
        json = 'IgstAmt' )

      ( abap = 'CGSTAMT'
        json = 'CgstAmt' )

      ( abap = 'SGSTAMT'
        json = 'SgstAmt' )

      ( abap = 'CESRT'
        json = 'CesRt' )

      ( abap = 'CESAMT'
        json = 'CesAmt' )

      ( abap = 'CESNONADVLAMT'
        json = 'CesNonAdvlAmt' )

      ( abap = 'STATECESRT'
        json = 'StateCesRt' )

      ( abap = 'STATECESAMT'
        json = 'StateCesAmt' )

      ( abap = 'STATECESNONADVLAMT'
        json = 'StateCesNonAdvlAmt' )

      ( abap = 'OTHCHRG'
        json = 'OthChrg' )

      ( abap = 'TOTITEMVAL'
        json = 'TotItemVal' )

      ( abap = 'ASSVAL'
        json = 'AssVal' )

      ( abap = 'CGSTVAL'
        json = 'CgstVal' )

      ( abap = 'SGSTVAL'
        json = 'SgstVal' )

      ( abap = 'IGSTVAL'
        json = 'IgstVal' )

      ( abap = 'CESVAL'
        json = 'CesVal' )

      ( abap = 'STCESVAL'
        json = 'StCesVal' )

      ( abap = 'RNDOFFAMT'
        json = 'RndOffAmt' )

      ( abap = 'TOTINVVAL'
        json = 'TotInvVal' )

    ).


    "==================================================
    " STEP 01 - Domestic RCM serialization
    "
    " Preserve original payload structure.
    "==================================================

    IF is_payload-trandtls-suptyp = 'RCMDOM'.

      IF im_origin_country IS NOT INITIAL.

        RETURN.

      ENDIF.


      rv_json = /ui2/cl_json=>serialize(

        data = is_payload

        compress = abap_false

        pretty_name =
          /ui2/cl_json=>pretty_mode-camel_case

        name_mappings = lt_mapping

      ).


      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Validate import scenario
    "==================================================

    IF is_payload-trandtls-suptyp <> 'RCMIMP'

       OR strlen( im_origin_country ) <> 2

       OR im_origin_country = 'IN'

       OR im_origin_country
            CN 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'

       OR is_payload-sellerdtls-stcd <> '96'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 03 - Prepare RCMIMP header
    "==================================================

    ls_import-version =
      is_payload-version.

    ls_import-trandtls =
      is_payload-trandtls.

    ls_import-docdtls =
      is_payload-docdtls.

    ls_import-buyerdtls =
      is_payload-buyerdtls.

    ls_import-valdtls =
      is_payload-valdtls.


    "RCMIMP foreign seller PIN placeholder

    ls_import-sellerdtls =
      CORRESPONDING #( is_payload-sellerdtls ).

    ls_import-sellerdtls-pin = 999999.


    "==================================================
    " STEP 04 - Prepare RCMIMP items
    "==================================================

    LOOP AT is_payload-itemlist INTO DATA(ls_item).


      APPEND INITIAL LINE
        TO ls_import-itemlist
        ASSIGNING FIELD-SYMBOL(<ls_import_item>).


      <ls_import_item> =
        CORRESPONDING #( ls_item ).


      <ls_import_item>-orgcntry =
        im_origin_country.


    ENDLOOP.


    "==================================================
    " STEP 05 - Serialize RCMIMP payload
    "==================================================

    rv_json = /ui2/cl_json=>serialize(

      data = ls_import

      compress = abap_false

      pretty_name =
        /ui2/cl_json=>pretty_mode-camel_case

      name_mappings = lt_mapping

    ).

  ENDMETHOD.


  METHOD if_oo_adt_classrun~main.

    TYPES:
      BEGIN OF ty_test,
        bukrs         TYPE bukrs,
        docno         TYPE zei_j_1ig_docno,
        gjahr         TYPE gjahr,
        doc_type      TYPE c LENGTH 2,
        expected_type TYPE c LENGTH 3,
      END OF ty_test.

    DATA lt_tests TYPE STANDARD TABLE OF ty_test
                  WITH EMPTY KEY.

    DATA:
      lv_item_json TYPE string,
      lv_full_json TYPE string,
      lv_status    TYPE c LENGTH 1,
      lv_message   TYPE string.

    CONSTANTS lc_separator TYPE string VALUE
      '=================================================='.

    lt_tests = VALUE #(

      " Domestic FI Invoice
      ( bukrs = '1000' docno = '1900000018'
        gjahr = '2026' doc_type = 'VI' expected_type = 'INV' )

      " Domestic FI Credit Note
      ( bukrs = '1000' docno = '1700000002'
        gjahr = '2026' doc_type = 'VN' expected_type = 'CRN' )

      " Domestic MM Invoice
      ( bukrs = '1000' docno = '5100000169'
        gjahr = '2026' doc_type = 'RE' expected_type = 'INV' )

      " Domestic MM Credit Note
      ( bukrs = '1000' docno = '0100000092'
        gjahr = '2026' doc_type = 'RR' expected_type = 'CRN' )

      " Import of Services - FI Invoice
      ( bukrs = '1000' docno = '1900000019'
        gjahr = '2026' doc_type = 'VI' expected_type = 'INV' )

      " Import of Services - MM Invoice
      ( bukrs = '1000' docno = '5100000171'
        gjahr = '2026' doc_type = 'RE' expected_type = 'INV' )

    ).

    out->write( lc_separator ).
    out->write( 'RCM - COMBINED REGRESSION TEST' ).
    out->write( 'READ ONLY - NO IRN SUBMISSION' ).
    out->write( lc_separator ).

    LOOP AT lt_tests INTO DATA(ls_test).

      CLEAR:
        lv_item_json,
        lv_full_json,
        lv_status,
        lv_message.

      out->write( lc_separator ).
      out->write( |FI Document Type : { ls_test-doc_type }| ).
      out->write( |Company Code     : { ls_test-bukrs }| ).
      out->write( |Document Number  : { ls_test-docno }| ).
      out->write( |Fiscal Year      : { ls_test-gjahr }| ).
      out->write( |Expected Type    : { ls_test-expected_type }| ).

      " Read actual RCM header
      SELECT *
        FROM zi_billing_inv_rcm
        WHERE companycode     = @ls_test-bukrs
          AND billingdocument = @ls_test-docno
          AND fiscalyear      = @ls_test-gjahr
        INTO TABLE @DATA(lt_header).

      out->write( 'RCM HEADER DATA' ).
      out->write( lt_header ).

      IF lines( lt_header ) <> 1.
        out->write( 'FAIL: Missing or duplicate RCM header.' ).
        CONTINUE.
      ENDIF.

      DATA(ls_header) = lt_header[ 1 ].

      IF ls_header-billingdocumenttype <> ls_test-doc_type
         OR ls_header-einvoicedocumenttype <>
            ls_test-expected_type.

        out->write( 'FAIL: Document classification mismatch.' ).
        CONTINUE.

      ENDIF.

      " Read signed accounting items
      SELECT *
        FROM zi_einv_rcm_item
        WHERE companycode        = @ls_test-bukrs
          AND accountingdocument = @ls_test-docno
          AND fiscalyear         = @ls_test-gjahr
        ORDER BY accountingdocumentitem
        INTO TABLE @DATA(lt_items).

      out->write( 'ACCOUNTING ITEMS' ).
      out->write( lt_items ).

      " Read signed tax aggregation
      SELECT *
        FROM zi_einv_rcm_item_tax
        WHERE companycode        = @ls_test-bukrs
          AND accountingdocument = @ls_test-docno
          AND fiscalyear         = @ls_test-gjahr
        ORDER BY taxitemgroup, taxcode
        INTO TABLE @DATA(lt_taxes).

      out->write( 'RCM TAX AGGREGATION' ).
      out->write( lt_taxes ).

      " Test 1 - Item JSON
      create_item_json(
        EXPORTING
          im_bukrs   = ls_test-bukrs
          im_docno   = ls_test-docno
          im_year    = ls_test-gjahr
        IMPORTING
          ev_json    = lv_item_json
          ev_status  = lv_status
          ev_message = lv_message ).

      out->write( 'ITEM JSON TEST' ).
      out->write( |Status  : { lv_status }| ).
      out->write( |Message : { lv_message }| ).

      IF lv_status <> gc_success.
        out->write( 'FAIL: Item JSON generation.' ).
        CONTINUE.
      ENDIF.

      out->write( lv_item_json ).

      CLEAR: lv_status, lv_message.

      " Test 2 - Full JSON
      create_full_json_preview(
        EXPORTING
          im_bukrs   = ls_test-bukrs
          im_docno   = ls_test-docno
          im_year    = ls_test-gjahr
        IMPORTING
          ev_json    = lv_full_json
          ev_status  = lv_status
          ev_message = lv_message ).

      out->write( 'FULL JSON TEST' ).
      out->write( |Status  : { lv_status }| ).
      out->write( |Message : { lv_message }| ).

      IF lv_status = gc_success
         AND lv_full_json IS NOT INITIAL.

        out->write( lv_full_json ).
        out->write( 'PASS: JSON preview generation.' ).

      ELSE.

        out->write( 'FAIL: Full JSON generation.' ).

      ENDIF.

    ENDLOOP.

    out->write( lc_separator ).
    out->write( 'END OF COMBINED REGRESSION TEST' ).
    out->write( lc_separator ).

  ENDMETHOD.

  METHOD submit_irn_http.

    DATA:
      lo_http_client TYPE REF TO if_web_http_client,
      lv_json        TYPE string,
      lv_gstin       TYPE string,
      lv_username    TYPE string,
      lv_token       TYPE string.

    rs_result-status = 'E'.

    "====================================================
    " STEP 01 - Live API safety restriction
    "====================================================

    IF gc_live_irn_enabled <> abap_true.

      rs_result-status = 'B'.

      rs_result-message =
        'Live ExpoundTax submission is disabled.'.

      RETURN.

    ENDIF.

    "====================================================
    " STEP 01A - Controlled sandbox generation scope
    "====================================================

    IF iv_recovery = abap_true
       OR zcl_einv_rcm_request=>is_sandbox_generation_allowed(
            im_bukrs = im_bukrs
            im_docno = im_docno
            im_year  = im_year
            im_type  = im_type
          ) <> abap_true.

      rs_result-status = 'B'.

      rs_result-message =
        'Only designated sandbox initial submissions are permitted.'.

      RETURN.

    ENDIF.


    TRY.

        "================================================
        " STEP 02 - Read persisted processing request
        "================================================

        SELECT SINGLE *
          FROM zteinv_rcm_req
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @DATA(ls_request).

        IF sy-subrc <> 0.

          rs_result-message =
            'Processing request not found.'.

          RETURN.

        ENDIF.


        "================================================
        " STEP 03 - Validate processing state
        "
        " No simulation request can reach the API.
        " Initial submission only; no automatic retry.
        "================================================

        IF ls_request-proc_mode <> 'P'
           OR ( ls_request-req_status <> 'PROCESSING'
                AND ( iv_recovery <> abap_true
                      OR ls_request-req_status <> 'UNKNOWN' ) )
           OR ls_request-attempt_count <> 1.

          rs_result-message =
            'Request not authorized for initial submission.'.

          RETURN.

        ENDIF.


        IF ls_request-doc_type <> 'RE'
   AND ls_request-doc_type <> 'VI'
   AND ls_request-doc_type <> 'RR'
   AND ls_request-doc_type <> 'VN'.

          rs_result-message =
            'Document type not enabled for live submission.'.

          RETURN.

        ENDIF.


        "================================================
        " STEP 04 - Prevent existing IRN resubmission
        "================================================

        SELECT COUNT( * )
          FROM zei_invrefnum
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @DATA(lv_irn_count).

        IF lv_irn_count > 0.

          rs_result-message =
            'Existing IRN record found.'.

          RETURN.

        ENDIF.


        "================================================
        " STEP 05 - Read persisted JSON
        "
        " Use original staged payload, not regenerated JSON.
        "================================================

        SELECT SINGLE einv_json
          FROM ztsd_einv_json
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @lv_json.

        IF sy-subrc <> 0 OR lv_json IS INITIAL
           OR ( iv_expected_json IS SUPPLIED AND lv_json <> iv_expected_json )
           OR ( iv_recovery = abap_true AND iv_expected_json IS INITIAL ).

          rs_result-message =
            'Persisted JSON payload is missing or differs from the approved request.'.

          RETURN.

        ENDIF.


        "================================================
        " STEP 06 - Determine authentication GSTIN
        "================================================

        lv_gstin = ls_request-gstin.

        IF strlen( lv_gstin ) <> 15.

          rs_result-message =
            'Invalid recipient GSTIN.'.

          RETURN.

        ENDIF.


        "================================================
        " STEP 07 - Read existing ExpoundTax configuration
        "================================================

        SELECT param1,
               param2,
               param3
          FROM zei_api_url
          WHERE method = 'GEN_EINV'
            AND param1 = @lv_gstin
          INTO TABLE @DATA(lt_config).

        IF lines( lt_config ) <> 1.

          rs_result-message =
            'ExpoundTax configuration missing or duplicated.'.

          RETURN.

        ENDIF.

        DATA(ls_config) = lt_config[ 1 ].

        IF ls_config-param2 IS INITIAL
           OR ls_config-param3 IS INITIAL.

          rs_result-message =
            'ExpoundTax credentials are missing.'.

          RETURN.

        ENDIF.

        lv_username = ls_config-param2.

        lv_token = |Token { ls_config-param3 }|.


        "================================================
        " STEP 08 - Resolve communication destination
        "================================================

        DATA(lo_destination) =
          cl_http_destination_provider=>create_by_comm_arrangement(
            comm_scenario = 'ZCOMM_TO_EXPOUNDTAX'
            service_id    = 'ZEXPTAX_IRN_GENERATE_REST'
          ).


        lo_http_client =
          cl_web_http_client_manager=>create_by_http_destination(
            i_destination = lo_destination
          ).


        "================================================
        " STEP 09 - Prepare HTTP request
        "================================================

        DATA(lo_request) =
          lo_http_client->get_http_request( ).


        lo_request->set_header_field(
          i_name  = 'Content-Type'
          i_value = 'application/json'
        ).

        lo_request->set_header_field(
          i_name  = 'Accept'
          i_value = 'application/json'
        ).

        lo_request->set_header_field(
          i_name  = 'Authorization'
          i_value = lv_token
        ).

        lo_request->set_header_field(
          i_name  = 'username'
          i_value = lv_username
        ).

        lo_request->set_header_field(
          i_name  = 'gstin'
          i_value = lv_gstin
        ).

        lo_request->set_text(
          i_text = lv_json
        ).


        "================================================
        " STEP 10 - Actual HTTP submission
        "
        " Unreachable while safety switch is disabled.
        "================================================

        rs_result-post_attempted = abap_true.

        DATA(lo_response) =
          lo_http_client->execute(
            i_method = if_web_http_client=>post
          ).


        "================================================
        " STEP 11 - Capture HTTP response
        "================================================

        DATA(ls_http_status) =
          lo_response->get_status( ).

        rs_result-http_code =
          ls_http_status-code.

        rs_result-response_body =
          lo_response->get_text( ).

        rs_result-status = 'R'.

        rs_result-message =
          |HTTP response received: { rs_result-http_code }|.


      CATCH cx_root.

        IF rs_result-post_attempted = abap_true.

          "Submission may have reached ExpoundTax.
          "Never assume that IRN generation failed.

          rs_result-status = 'U'.

          rs_result-message =
            'Submission outcome unknown. Reconciliation required.'.

        ELSE.

          rs_result-status = 'E'.

          rs_result-message =
            'ExpoundTax request preparation failed.'.

        ENDIF.

    ENDTRY.


    "====================================================
    " STEP 12 - Close HTTP client
    "====================================================

    IF lo_http_client IS BOUND.

      TRY.

          lo_http_client->close( ).

        CATCH cx_root.

          "Do not overwrite the captured submission outcome.

      ENDTRY.

    ENDIF.


    "No database INSERT
    "No database UPDATE
    "No COMMIT WORK
    "No COMMIT ENTITIES
    "No automatic retry

  ENDMETHOD.


  METHOD is_live_irn_enabled.

    rv_enabled = gc_live_irn_enabled.

  ENDMETHOD.
ENDCLASS.
