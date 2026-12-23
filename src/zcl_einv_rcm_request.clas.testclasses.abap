CLASS ltc_request_document_type DEFINITION DEFERRED.

CLASS zcl_einv_rcm_request DEFINITION
  LOCAL FRIENDS ltc_request_document_type.


CLASS ltc_request_document_type DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    DATA mo_sql TYPE REF TO if_osql_test_environment.

    METHODS teardown.

    METHODS:
      test_productive_type_policy    FOR TESTING,
      test_vi_simulation_rejected    FOR TESTING,
      test_productive_switches_off   FOR TESTING,
      test_inv_crn_payload_policy    FOR TESTING,
      test_crn_simulation_rejected   FOR TESTING,
      test_live_document_scope       FOR TESTING.

    METHODS assert_simulation_rejected
      IMPORTING
        iv_document_type TYPE zei_invrefnum-doc_type
        iv_einv_type     TYPE zi_billing_inv_rcm-einvoicedocumenttype.

ENDCLASS.


CLASS ltc_request_document_type IMPLEMENTATION.

  METHOD teardown.

    IF mo_sql IS BOUND.
      mo_sql->destroy( ).
      CLEAR mo_sql.
    ENDIF.

  ENDMETHOD.


  METHOD test_productive_type_policy.

    DATA lv_blank_type TYPE zei_invrefnum-doc_type.

    "==================================================
    " Supported productive accounting document types
    "==================================================

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_request=>is_productive_document_type(
              iv_document_type = 'RE'
            )
      exp = abap_true
      msg = 'RE must pass the productive document-type check.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_request=>is_productive_document_type(
              iv_document_type = 'VI'
            )
      exp = abap_true
      msg = 'VI must pass the productive document-type check.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_request=>is_productive_document_type(
              iv_document_type = 'RR'
            )
      exp = abap_true
      msg = 'RR must pass the productive document-type check.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_request=>is_productive_document_type(
              iv_document_type = 'VN'
            )
      exp = abap_true
      msg = 'VN must pass the productive document-type check.'
    ).

    "==================================================
    " Unsupported accounting document types
    "==================================================

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_request=>is_productive_document_type(
              iv_document_type = 'SA'
            )
      exp = abap_false
      msg = 'An unsupported document type must be rejected.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_request=>is_productive_document_type(
              iv_document_type = lv_blank_type
            )
      exp = abap_false
      msg = 'A blank document type must be rejected.'
    ).

  ENDMETHOD.


  METHOD test_vi_simulation_rejected.

    assert_simulation_rejected(
      iv_document_type = 'VI'
      iv_einv_type     = 'INV'
    ).

  ENDMETHOD.


  METHOD test_crn_simulation_rejected.

    assert_simulation_rejected(
      iv_document_type = 'RE'
      iv_einv_type     = 'CRN'
    ).

  ENDMETHOD.


  METHOD assert_simulation_rejected.

    CONSTANTS:
      lc_company TYPE bukrs VALUE '1000',
      lc_docno   TYPE zei_j_1ig_docno VALUE '5100000040',
      lc_year    TYPE gjahr VALUE '2026'.

    DATA:
      lt_headers TYPE STANDARD TABLE OF
        zi_billing_inv_rcm WITH EMPTY KEY,

      lt_items   TYPE STANDARD TABLE OF
        zi_einv_rcm_item WITH EMPTY KEY,

      lt_taxes   TYPE STANDARD TABLE OF
        zi_einv_rcm_item_tax WITH EMPTY KEY.

    "==================================================
    " STEP 01 - Create isolated SQL test environment
    "==================================================

    mo_sql = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #(
        ( 'ZI_BILLING_INV_RCM' )
        ( 'ZEI_INVREFNUM' )
        ( 'ZI_EINV_RCM_ITEM' )
        ( 'ZI_EINV_RCM_ITEM_TAX' )
      )
    ).

    "==================================================
    " STEP 02 - Prepare synthetic document header
    "
    " Posting date intentionally remains initial.
    " The document-type guard must reject the request
    " before subsequent posting-date validation.
    "==================================================

    lt_headers = VALUE #(
      (
        companycode          = lc_company
        billingdocument      = lc_docno
        fiscalyear           = lc_year
        billingdocumenttype  = iv_document_type
        einvoicedocumenttype = iv_einv_type
        companycodecurrency  = 'INR'

        supplier             = '0000000001'
        suppliercount        = 1
        isunregistered       = abap_true

        businessplace        = 'TEST'
        businessplacecount   = 1

        irnrecordcount       = 0
        irnstatus1           = 'Pending'
      )
    ).

    "==================================================
    " STEP 03 - Prepare accounting item fixture
    "==================================================

    lt_items = VALUE #(
      (
        companycode            = lc_company
        accountingdocument     = lc_docno
        fiscalyear             = lc_year
        accountingdocumentitem = '001'

        taxitemgroup           = '001'
        taxcode                = 'P7'

        transactioncurrency    = 'INR'
        companycodecurrency    = 'INR'
      )
    ).

    "==================================================
    " STEP 04 - Prepare tax group fixture
    "==================================================

    lt_taxes = VALUE #(
      (
        companycode         = lc_company
        accountingdocument  = lc_docno
        fiscalyear          = lc_year

        taxitemgroup        = '001'
        taxcode             = 'P7'

        transactioncurrency = 'INR'
        companycodecurrency = 'INR'
      )
    ).

    "==================================================
    " STEP 05 - Populate isolated SQL doubles
    "==================================================

    mo_sql->insert_test_data(
      i_data   = lt_headers
      i_client = sy-mandt
    ).

    mo_sql->insert_test_data(
      i_data   = lt_items
      i_client = sy-mandt
    ).

    mo_sql->insert_test_data(
      i_data   = lt_taxes
      i_client = sy-mandt
    ).

    "==================================================
    " STEP 06 - Execute simulation request
    "==================================================

    DATA(lo_request) = NEW zcl_einv_rcm_request( ).

    DATA(ls_result) = lo_request->stage_simulation(
      im_bukrs = lc_company
      im_docno = lc_docno
      im_year  = lc_year
    ).

    "==================================================
    " STEP 07 - Verify simulation policy rejection
    "==================================================

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-documenttype
      exp = iv_document_type
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_request=>gc_error
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-message
      exp = 'Document type not enabled for IRN processing.'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-json_payload
    ).

  ENDMETHOD.


  METHOD test_productive_switches_off.

    "==================================================
    " STEP 01 - Verify productive safety switches
    "==================================================

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_request=>is_productive_enabled( )
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm=>is_live_irn_enabled( )
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_cancel=>is_live_cancel_enabled( )
      exp = abap_false
    ).

    "==================================================
    " STEP 02 - Confirm productive staging is blocked
    "==================================================

    DATA(lo_request) = NEW zcl_einv_rcm_request( ).

    DATA(ls_result) = lo_request->stage_productive(
      im_bukrs = '1000'
      im_docno = '5100000040'
      im_year  = '2026'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_request=>gc_error
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-message
      exp = 'Productive request staging is disabled.'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-json_payload
    ).

  ENDMETHOD.


  METHOD test_inv_crn_payload_policy.

    DATA lt_suppliers TYPE STANDARD TABLE OF
      i_supplier WITH EMPTY KEY.

    "==================================================
    " STEP 01 - Isolate supplier master dependency
    "==================================================

    mo_sql = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #(
        ( 'I_SUPPLIER' )
      )
    ).

    lt_suppliers = VALUE #(
      ( supplier = '0000999991' country = 'IN' )
      ( supplier = '0000999992' country = 'HK' )
    ).

    mo_sql->insert_test_data(
      i_data   = lt_suppliers
      i_client = sy-mandt
    ).

    "==================================================
    " STEP 02 - Execute independent supply scenarios
    "
    " Case 1: RCMDOM Interstate
    " Case 2: RCMDOM Intrastate
    " Case 3: RCMIMP Import of services
    "==================================================

    DO 3 TIMES.

      DATA(lv_case) = sy-index.

      DATA(lv_supply) = COND string(
        WHEN lv_case = 3 THEN 'RCMIMP'
        ELSE 'RCMDOM'
      ).

      DATA(lv_supplier) = COND i_supplier-supplier(
        WHEN lv_case = 3 THEN '0000999992'
        ELSE '0000999991'
      ).

      DATA(lv_seller_state) = SWITCH string(
        lv_case
        WHEN 1 THEN '23'
        WHEN 2 THEN '27'
        ELSE '96'
      ).

      DATA(lv_pin) = COND i(
        WHEN lv_case = 3 THEN 999999
        ELSE 440016
).

      DATA(lv_origin) = COND string(
        WHEN lv_case = 3 THEN 'HK'
        ELSE ``
      ).

      DATA(lv_cgst) = COND zcl_einv_rcm=>ty_amount(
        WHEN lv_case = 2 THEN 9
        ELSE 0
      ).

      DATA(lv_igst) = COND zcl_einv_rcm=>ty_amount(
        WHEN lv_case = 2 THEN 0
        ELSE 18
      ).

      "================================================
      " STEP 03 - Execute INV and CRN independently
      "================================================

      DO 2 TIMES.

        DATA(lv_einv_type) = COND string(
          WHEN sy-index = 1 THEN 'INV'
          ELSE 'CRN'
        ).

        DATA(lv_sign) = COND i(
          WHEN lv_einv_type = 'CRN' THEN 1
          ELSE -1
        ).

        DATA(lv_context) =
          |{ lv_supply }/{ lv_einv_type }/Case { lv_case }|.

        "==============================================
        " STEP 04 - Prepare signed SAP header
        "==============================================

        DATA(ls_header) = VALUE zcl_einv_rcm=>ty_header(
          billingdocumenttype  = 'RE'
          einvoicedocumenttype = lv_einv_type
          companycodecurrency  = 'INR'

          supplier             = lv_supplier
          suppliercount        = 1
          isunregistered       = abap_true
          suppliergstin        = 'URP'

          rcmcgstamount        = lv_cgst * lv_sign
          rcmsgstamount        = lv_cgst * lv_sign
          rcmigstamount        = lv_igst * lv_sign
        ).

        "==============================================
        " STEP 05 - Prepare statutory payload
        "==============================================

        DATA(ls_payload) =
          VALUE zcl_einv_rcm_request=>ty_payload_header(

            version = '1.1'

            docdtls = VALUE #(
              typ = lv_einv_type
              no  = 'UNITTEST001'
              dt  = '14/12/2026'
            )

            trandtls = VALUE #(
              taxsch      = 'GST'
              suptyp      = lv_supply
              regrev      = 'Y'
              igstonintra = 'N'
            )

            sellerdtls = VALUE #(
              gstin = 'URP'
              lglnm = 'Test Supplier'
              addr1 = 'Test Address'
              loc   = 'Test City'
              stcd  = lv_seller_state
              pin   = lv_pin
            )

            buyerdtls = VALUE #(
              gstin = '27AAAAA0000A1Z5'
              pos   = '27'
              stcd  = '27'
            )

            itemlist = VALUE #(
              (
                slno     = '1'
                isservc  = 'Y'
                hsncd    = '9967'
                orgcntry = lv_origin

                assamt   = 100
                gstrt    = 18

                cgstamt  = lv_cgst
                sgstamt  = lv_cgst
                igstamt  = lv_igst
              )
            )

            valdtls = VALUE #(
              assval    = 100
              cgstval   = lv_cgst
              sgstval   = lv_cgst
              igstval   = lv_igst
              totinvval = 118
            )
          ).

        "==============================================
        " CASE A - Valid payload must pass
        "==============================================

        DATA(lv_error) =
          zcl_einv_rcm_request=>validate_supply_payload(
            is_header  = ls_header
            is_payload = ls_payload
          ).

        cl_abap_unit_assert=>assert_initial(
          act = lv_error
          msg = |{ lv_context }: { lv_error }|
        ).

        "==============================================
        " CASE B - Reject incorrect INV/CRN category
        "==============================================

        DATA(ls_bad_payload) = ls_payload.

        ls_bad_payload-docdtls-typ = COND string(
          WHEN lv_einv_type = 'INV' THEN 'CRN'
          ELSE 'INV'
        ).

        cl_abap_unit_assert=>assert_equals(
          act = zcl_einv_rcm_request=>validate_supply_payload(
                  is_header  = ls_header
                  is_payload = ls_bad_payload
                )
          exp = 'Invalid common RCM transaction attributes.'
          msg = lv_context
        ).

        "==============================================
        " CASE C - Reject incorrect CGST or IGST sign
        "==============================================

        DATA(ls_bad_header) = ls_header.

        IF lv_case = 2.

          ls_bad_header-rcmcgstamount =
            - ls_bad_header-rcmcgstamount.

        ELSE.

          ls_bad_header-rcmigstamount =
            - ls_bad_header-rcmigstamount.

        ENDIF.

        cl_abap_unit_assert=>assert_equals(
          act = zcl_einv_rcm_request=>validate_supply_payload(
                  is_header  = ls_bad_header
                  is_payload = ls_payload
                )
          exp = 'Header GST signs do not match E-Invoice classification.'
          msg = lv_context
        ).

        "==============================================
        " CASE D - Independently reject incorrect SGST
        "==============================================

        IF lv_case = 2.

          ls_bad_header = ls_header.

          ls_bad_header-rcmsgstamount =
            - ls_bad_header-rcmsgstamount.

          cl_abap_unit_assert=>assert_equals(
            act = zcl_einv_rcm_request=>validate_supply_payload(
                    is_header  = ls_bad_header
                    is_payload = ls_payload
                  )
            exp = 'Header GST signs do not match E-Invoice classification.'
            msg = lv_context
          ).

        ENDIF.

        "==============================================
        " CASE E - Correct sign but incorrect GST value
        "==============================================

        ls_bad_header = ls_header.

        IF lv_case = 2.

          ls_bad_header-rcmcgstamount =
            ls_bad_header-rcmcgstamount + lv_sign.

        ELSE.

          ls_bad_header-rcmigstamount =
            ls_bad_header-rcmigstamount + lv_sign.

        ENDIF.

        cl_abap_unit_assert=>assert_equals(
          act = zcl_einv_rcm_request=>validate_supply_payload(
                  is_header  = ls_bad_header
                  is_payload = ls_payload
                )
          exp = 'JSON taxes do not reconcile with SAP posting.'
          msg = lv_context
        ).

      ENDDO.

    ENDDO.

  ENDMETHOD.

  METHOD test_live_document_scope.

    TYPES:
      BEGIN OF ty_case,
        bukrs    TYPE bukrs,
        docno    TYPE zei_j_1ig_docno,
        gjahr    TYPE gjahr,
        doc_type TYPE zei_invrefnum-doc_type,
        allowed  TYPE abap_bool,
      END OF ty_case.

    DATA lt_cases TYPE STANDARD TABLE OF ty_case
                  WITH EMPTY KEY.

    DATA(lv_allowed) = xsdbool(
      ( sy-sysid = 'ELN' OR sy-sysid = 'FYU' )
      AND sy-mandt = '100'
    ).

    lt_cases = VALUE #(

      "Supported document types
      ( bukrs = '1000' docno = '1900000099'
        gjahr = '2026' doc_type = 'VI' allowed = lv_allowed )

      ( bukrs = '1000' docno = '1700000099'
        gjahr = '2026' doc_type = 'VN' allowed = lv_allowed )

      ( bukrs = '1000' docno = '5100000099'
        gjahr = '2026' doc_type = 'RE' allowed = lv_allowed )

      ( bukrs = '1000' docno = '0100000099'
        gjahr = '2026' doc_type = 'RR' allowed = lv_allowed )

      "Alternative company code
      ( bukrs = '2000' docno = '1900000099'
        gjahr = '2026' doc_type = 'VI' allowed = lv_allowed )

      "Alternative fiscal year
      ( bukrs = '1000' docno = '1900000099'
        gjahr = '2027' doc_type = 'VI' allowed = lv_allowed )

      "Excluded test company
      ( bukrs = 'TST0' docno = '1900000099'
        gjahr = '2026' doc_type = 'VI' )

      "Unsupported document type
      ( bukrs = '1000' docno = '1900000099'
        gjahr = '2026' doc_type = 'SA' )

      "Missing document number
      ( bukrs = '1000'
        gjahr = '2026' doc_type = 'RE' )

      "Zero document number
      ( bukrs = '1000' docno = '0000000000'
        gjahr = '2026' doc_type = 'RE' )

      "Missing document type
      ( bukrs = '1000' docno = '5100000099'
        gjahr = '2026' )

      "Missing company code
      ( docno = '5100000099'
        gjahr = '2026' doc_type = 'RE' )

      "Missing fiscal year
      ( bukrs = '1000' docno = '5100000099'
        doc_type = 'RE' )

      ( )
    ).

    LOOP AT lt_cases INTO DATA(ls_case).

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_request=>is_live_document_allowed(
                im_bukrs = ls_case-bukrs
                im_docno = ls_case-docno
                im_year  = ls_case-gjahr
                im_type  = ls_case-doc_type
              )
        exp = ls_case-allowed
        msg = |Live scope: { sy-sysid }/{ sy-mandt }/| &&
              |{ ls_case-bukrs }/{ ls_case-docno }/| &&
              |{ ls_case-gjahr }/{ ls_case-doc_type }|
      ).

    ENDLOOP.

  ENDMETHOD.
ENDCLASS.
