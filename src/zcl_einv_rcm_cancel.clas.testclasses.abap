CLASS ltc_cancel DEFINITION DEFERRED.

CLASS zcl_einv_rcm_cancel DEFINITION
  LOCAL FRIENDS ltc_cancel.


CLASS ltc_cancel DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CONSTANTS gc_irn TYPE string VALUE
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'.

    METHODS:

      test_valid_payload   FOR TESTING,

      test_invalid_irn     FOR TESTING,

      test_invalid_reason  FOR TESTING,

      test_blank_remarks   FOR TESTING,

      test_remarks_length  FOR TESTING,

      test_json_escape     FOR TESTING,

      test_cancel_disabled FOR TESTING.

    DATA mo_sql TYPE REF TO if_osql_test_environment.

    METHODS:
      teardown,
      test_original_header      FOR TESTING,
      test_original_identity    FOR TESTING,
      test_prepare_cancel_guard FOR TESTING.

    METHODS make_request
      IMPORTING
        iv_type           TYPE zei_invrefnum-doc_type DEFAULT 'RE'
      RETURNING
        VALUE(rs_request) TYPE zteinv_rcm_req.

    METHODS make_json
      IMPORTING
        iv_einv_type   TYPE string DEFAULT 'INV'
        iv_supply      TYPE string DEFAULT 'RCMDOM'
      RETURNING
        VALUE(rv_json) TYPE string.

    METHODS test_cancel_response_clock FOR TESTING.

ENDCLASS.



CLASS ltc_cancel IMPLEMENTATION.

  METHOD test_valid_payload.

    DATA(ls_result) =
      zcl_einv_rcm_cancel=>build_payload(
        im_irn     = gc_irn
        im_reason  = '2'
        im_remarks = 'Data entry mistake'
      ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-success
    ).

    DATA(lv_expected) =
        `{"irn":"` && gc_irn
      && `","CnlRsn":"2",`
      && `"CnlRem":"Data entry mistake"}`.

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-json_payload
      exp = lv_expected
    ).

  ENDMETHOD.



  METHOD test_invalid_irn.

    DATA(ls_result) =
      zcl_einv_rcm_cancel=>build_payload(
        im_irn     = 'INVALID_IRN'
        im_reason  = '2'
        im_remarks = 'Data entry mistake'
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-success
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-json_payload
    ).

  ENDMETHOD.



  METHOD test_invalid_reason.

    DATA(ls_result) =
      zcl_einv_rcm_cancel=>build_payload(
        im_irn     = gc_irn
        im_reason  = '9'
        im_remarks = 'Invalid reason test'
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-success
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-json_payload
    ).

  ENDMETHOD.



  METHOD test_blank_remarks.

    DATA(ls_result) =
      zcl_einv_rcm_cancel=>build_payload(
        im_irn     = gc_irn
        im_reason  = '2'
        im_remarks = `   `
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-success
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-json_payload
    ).

  ENDMETHOD.



  METHOD test_remarks_length.

    DATA(lv_remarks) =
      repeat(
        val = 'A'
        occ = 101
      ).

    DATA(ls_result) =
      zcl_einv_rcm_cancel=>build_payload(
        im_irn     = gc_irn
        im_reason  = '2'
        im_remarks = lv_remarks
      ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-success
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-json_payload
    ).

  ENDMETHOD.



  METHOD test_json_escape.

    DATA(ls_result) =
      zcl_einv_rcm_cancel=>build_payload(
        im_irn     = gc_irn
        im_reason  = '2'
        im_remarks = `Incorrect "Tax" entry`
      ).

    cl_abap_unit_assert=>assert_true(
      act = ls_result-success
    ).

    DATA(lv_expected) =
        `{"irn":"` && gc_irn
      && `","CnlRsn":"2",`
      && `"CnlRem":"Incorrect \"Tax\" entry"}`.

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-json_payload
      exp = lv_expected
    ).

  ENDMETHOD.



  METHOD test_cancel_disabled.

    "Mandatory safety restrictions

    cl_abap_unit_assert=>assert_false(
      act =
        zcl_einv_rcm_cancel=>is_live_cancel_enabled( )
    ).

    cl_abap_unit_assert=>assert_false(
      act =
        zcl_einv_rcm_request=>is_productive_enabled( )
    ).

    cl_abap_unit_assert=>assert_false(
      act =
        zcl_einv_rcm=>is_live_irn_enabled( )
    ).

    "Private HTTP method must return before reading
    "database or initiating external communication.

    DATA(ls_result) =
      zcl_einv_rcm_cancel=>submit_http(
        im_bukrs   = 'TST0'
        im_docno   = '9999999999'
        im_year    = '2099'
        im_type    = 'RE'
        im_reason  = '2'
        im_remarks = 'Unit test only'
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = 'B'
    ).

    cl_abap_unit_assert=>assert_false(
      act = ls_result-post_attempted
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-http_code
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_result-response_body
    ).

  ENDMETHOD.

  METHOD make_request.

    rs_request = VALUE #(
      client        = sy-mandt
      bukrs         = 'TST0'
      docno         = '9999999999'
      doc_year      = '2099'
      doc_type      = iv_type
      bupla         = 'TEST'
      gstin         = '27AAAAA0000A1Z5'
      odn           = 'TST-CANCEL-0001'
      odn_date      = '20990101'
      proc_mode     = 'P'
      req_status    = 'SUCCESS'
      attempt_count = 1
      created_by    = 'UNIT_TEST'
      created_on    = '20990101'
      created_at    = '120000'
    ).

  ENDMETHOD.


  METHOD make_json.

    rv_json =
      `{"Version":"1.1",` &&
      `"TranDtls":{"TaxSch":"GST",` &&
      `"SupTyp":"` && iv_supply && `",` &&
      `"RegRev":"Y","IgstOnIntra":"N"},` &&
      `"DocDtls":{"Typ":"` && iv_einv_type && `",` &&
      `"No":"TST-CANCEL-0001","Dt":"01/01/2099"},` &&
      `"SellerDtls":{"Gstin":"URP"},` &&
      `"BuyerDtls":{"Gstin":"27AAAAA0000A1Z5"}}`.

  ENDMETHOD.


  METHOD test_original_header.

    DATA(ls_request) = make_request( ).

    "Valid domestic invoice
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_cancel=>validate_original_invoice(
        is_request = ls_request
        iv_json    = make_json( )
      )
    ).

    "Valid import of services invoice
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_cancel=>validate_original_invoice(
        is_request = ls_request
        iv_json    = make_json( iv_supply = 'RCMIMP' )
      )
    ).

    "Valid RCM credit note
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_cancel=>validate_original_invoice(
        is_request           = make_request( iv_type = 'VN' )
        iv_json              = make_json( iv_einv_type = 'CRN' )
        iv_expected_doc_type = 'CRN'
      )
    ).

    DATA lt_invalid TYPE STANDARD TABLE OF string
                    WITH EMPTY KEY.

    lt_invalid = VALUE #(
      ( `` )
      ( `{}` )
      ( `not-json` )
      ( make_json( iv_einv_type = 'DBN' ) )
      ( make_json( iv_einv_type = `` ) )
      ( make_json( iv_supply = 'B2B' ) )
    ).

    DATA(lv_invalid) = make_json( ).

    REPLACE FIRST OCCURRENCE OF `"RegRev":"Y"`
      IN lv_invalid WITH `"RegRev":"N"`.

    APPEND lv_invalid TO lt_invalid.

    lv_invalid = make_json( ).

    REPLACE FIRST OCCURRENCE OF `"Gstin":"URP"`
      IN lv_invalid WITH `"Gstin":"27AAAAA0000A1Z5"`.

    APPEND lv_invalid TO lt_invalid.

    LOOP AT lt_invalid INTO DATA(lv_json).

      cl_abap_unit_assert=>assert_not_initial(
        act = zcl_einv_rcm_cancel=>validate_original_invoice(
          is_request = ls_request
          iv_json    = lv_json
        )
        msg = 'Invalid original document was accepted.'
      ).

    ENDLOOP.

  ENDMETHOD.


  METHOD test_original_identity.

    DATA(ls_request) = make_request( ).
    DATA(lv_json) = make_json( ).

    "Document number mismatch
    ls_request-odn = 'OTHER-DOCUMENT'.

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_cancel=>validate_original_invoice(
        is_request = ls_request
        iv_json    = lv_json
      )
      exp = 'Original generation JSON identity mismatch.'
    ).

    "Document date mismatch
    ls_request = make_request( ).
    ls_request-odn_date = '20990102'.

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_cancel=>validate_original_invoice(
        is_request = ls_request
        iv_json    = lv_json
      )
      exp = 'Original generation JSON identity mismatch.'
    ).

    "Registration mismatch
    ls_request = make_request( ).
    ls_request-gstin = '29AAAAA0000A1Z5'.

    cl_abap_unit_assert=>assert_equals(
      act = zcl_einv_rcm_cancel=>validate_original_invoice(
        is_request = ls_request
        iv_json    = lv_json
      )
      exp = 'Original generation JSON identity mismatch.'
    ).

    "Incomplete persisted identity
    ls_request = make_request( ).
    CLEAR ls_request-odn_date.

    cl_abap_unit_assert=>assert_not_initial(
      act = zcl_einv_rcm_cancel=>validate_original_invoice(
        is_request = ls_request
        iv_json    = lv_json
      )
    ).

  ENDMETHOD.


  METHOD test_prepare_cancel_guard.

    "Mandatory development safety controls
    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm_request=>is_productive_enabled( )
    ).

    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm=>is_live_irn_enabled( )
    ).

    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm_cancel=>is_live_cancel_enabled( )
    ).

    mo_sql = cl_osql_test_environment=>create(
      i_dependency_list = VALUE #(
        ( 'ZTEINV_RCM_REQ' )
        ( 'ZEI_INVREFNUM' )
        ( 'ZTSD_EINV_JSON' )
        ( 'ZI_BILLING_INV_RCM' )
        ( 'I_IN_BUSINESSPLACETAXDETAIL' )
      )
    ).

    TYPES:
      BEGIN OF ty_case,
        doc_type       TYPE zei_invrefnum-doc_type,
        json_type      TYPE string,
        current_type   TYPE string,
        supply         TYPE string,
        expected_error TYPE string,
      END OF ty_case.

    DATA lt_cases TYPE STANDARD TABLE OF ty_case
                  WITH EMPTY KEY.

    lt_cases = VALUE #(
  ( doc_type = 'RE'
    json_type = 'INV'
    current_type = 'INV'
    supply = 'RCMDOM' )

  ( doc_type = 'VI'
    json_type = 'INV'
    current_type = 'INV'
    supply = 'RCMIMP' )

  ( doc_type = 'RR'
    json_type = 'CRN'
    current_type = 'CRN'
    supply = 'RCMDOM' )

  ( doc_type = 'VN'
    json_type = 'CRN'
    current_type = 'CRN'
    supply = 'RCMDOM' )

  ( doc_type = 'RE'
    json_type = 'CRN'
    current_type = 'INV'
    supply = 'RCMDOM'
    expected_error =
      'Original RCM statutory document type mismatch.' )

  ( doc_type = 'VI'
    json_type = 'CRN'
    current_type = 'INV'
    supply = 'RCMDOM'
    expected_error =
      'Original RCM statutory document type mismatch.' )

  ( doc_type = 'RE'
    json_type = 'INV'
    current_type = 'CRN'
    supply = 'RCMDOM'
    expected_error =
      'Original RCM statutory document type mismatch.' )

  ( doc_type = 'VI'
    current_type = 'INV'
    supply = 'RCMDOM'
    expected_error =
      'Original generation JSON is missing or not unique.' )
).

    DATA:
      lt_request      TYPE STANDARD TABLE OF
        zteinv_rcm_req WITH EMPTY KEY,

      lt_irn          TYPE STANDARD TABLE OF
        zei_invrefnum WITH EMPTY KEY,

      lt_json         TYPE STANDARD TABLE OF
        ztsd_einv_json WITH EMPTY KEY,

      lt_header       TYPE STANDARD TABLE OF
        zi_billing_inv_rcm WITH EMPTY KEY,

      lt_registration TYPE STANDARD TABLE OF
        i_in_businessplacetaxdetail WITH EMPTY KEY.

    LOOP AT lt_cases INTO DATA(ls_case).

      mo_sql->clear_doubles( ).

      DATA(ls_request) =
        make_request( iv_type = ls_case-doc_type ).

      lt_request = VALUE #( ( ls_request ) ).

      lt_irn = VALUE #(
        (
          client     = sy-mandt
          bukrs      = ls_request-bukrs
          docno      = ls_request-docno
          doc_year   = ls_request-doc_year
          doc_type   = ls_request-doc_type
          version    = '001'
          bupla      = ls_request-bupla
          odn        = ls_request-odn
          odn_date   = ls_request-odn_date
          irn        = gc_irn
          irn_status = 'ACT'
          ack_no     = '123456789012345'
          ack_date   = '2099-01-01 12:00:00'
          signed_inv = 'UNIT_TEST_SIGNED_INVOICE'
          signed_qrcode = 'UNIT_TEST_SIGNED_QRCODE'
        )
      ).

      lt_header = VALUE #(
        (
          companycode          = ls_request-bukrs
          billingdocument      = ls_request-docno
          fiscalyear           = ls_request-doc_year
          billingdocumenttype  = ls_request-doc_type
          einvoicedocumenttype = ls_case-current_type
          businessplace        = ls_request-bupla
          businessplacecount   = 1
          suppliercount        = 1
          isunregistered       = abap_true
        )
      ).

      lt_registration = VALUE #(
        (
          companycode = ls_request-bukrs
          businessplace = ls_request-bupla
          in_gstidentificationnumber = ls_request-gstin
        )
      ).

      mo_sql->insert_test_data( lt_request ).
      mo_sql->insert_test_data( lt_irn ).

      mo_sql->insert_test_data(
        i_data   = lt_header
        i_client = sy-mandt
      ).

      mo_sql->insert_test_data(
        i_data   = lt_registration
        i_client = sy-mandt
      ).

      IF ls_case-json_type IS NOT INITIAL.

        lt_json = VALUE #(
          (
            client   = sy-mandt
            bukrs    = ls_request-bukrs
            docno    = ls_request-docno
            doc_year = ls_request-doc_year
            doc_type = ls_request-doc_type
            einv_json = make_json(
              iv_einv_type = ls_case-json_type
              iv_supply    = ls_case-supply
            )
          )
        ).

        mo_sql->insert_test_data( lt_json ).

      ENDIF.

      DATA(ls_result) =
        zcl_einv_rcm_cancel=>prepare_cancel(
          im_bukrs   = ls_request-bukrs
          im_docno   = ls_request-docno
          im_year    = ls_request-doc_year
          im_type    = ls_case-doc_type
          im_reason  = '4'
          im_remarks = 'Isolated cancellation test'
          iv_rap     = abap_true
        ).

      IF ls_case-expected_error IS INITIAL.

        cl_abap_unit_assert=>assert_true(
          act = ls_result-success
          msg = ls_result-message
        ).

        cl_abap_unit_assert=>assert_not_initial(
          act = ls_result-json_payload
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_result-irn
          exp = gc_irn
        ).

      ELSE.

        cl_abap_unit_assert=>assert_false(
          act = ls_result-success
        ).

        cl_abap_unit_assert=>assert_initial(
          act = ls_result-json_payload
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_result-message
          exp = ls_case-expected_error
        ).

      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD teardown.

    IF mo_sql IS BOUND.
      mo_sql->destroy( ).
      CLEAR mo_sql.
    ENDIF.

  ENDMETHOD.

    METHOD test_cancel_response_clock.

    TEST-INJECTION cancel_response_clock.
      lv_now = '20261216121141'.
    END-TEST-INJECTION.

    TYPES:
      BEGIN OF ty_case,
        description TYPE string,
        ack_date    TYPE string,
        cancel_date TYPE string,
        expected    TYPE abap_bool,
      END OF ty_case.

    DATA lt_cases TYPE STANDARD TABLE OF ty_case
                  WITH EMPTY KEY.

    lt_cases = VALUE #(

      ( description = 'Normal cancellation'
        ack_date    = '2026-12-16 17:40:33'
        cancel_date = '2026-12-16 17:41:40'
        expected    = abap_true )

      ( description = 'Observed 19-second clock skew'
        ack_date    = '2026-12-16 17:40:33'
        cancel_date = '2026-12-16 17:42:00'
        expected    = abap_true )

      ( description = '60-second clock skew'
        ack_date    = '2026-12-16 17:40:33'
        cancel_date = '2026-12-16 17:42:41'
        expected    = abap_true )

      ( description = '61-second clock skew'
        ack_date    = '2026-12-16 17:40:33'
        cancel_date = '2026-12-16 17:42:42'
        expected    = abap_false )

      ( description = 'Cancellation before acknowledgment'
        ack_date    = '2026-12-16 17:40:33'
        cancel_date = '2026-12-16 17:40:32'
        expected    = abap_false )

      ( description = 'Within 24 hours by one second'
        ack_date    = '2026-12-15 17:41:42'
        cancel_date = '2026-12-16 17:41:41'
        expected    = abap_true )

      ( description = 'Exactly 24 hours'
        ack_date    = '2026-12-15 17:41:41'
        cancel_date = '2026-12-16 17:41:41'
        expected    = abap_false )

      ( description = 'Clock skew cannot extend 24 hours'
        ack_date    = '2026-12-15 17:42:00'
        cancel_date = '2026-12-16 17:42:00'
        expected    = abap_false )

      ( description = 'Future original acknowledgment'
        ack_date    = '2026-12-16 17:41:42'
        cancel_date = '2026-12-16 17:42:00'
        expected    = abap_false )

      ( description = 'Invalid cancellation timestamp'
        ack_date    = '2026-12-16 17:40:33'
        cancel_date = 'INVALID'
        expected    = abap_false )

      ( description = 'Valid historical cancellation'
        ack_date    = '2026-12-14 17:40:33'
        cancel_date = '2026-12-14 17:42:00'
        expected    = abap_true )

    ).

    LOOP AT lt_cases INTO DATA(ls_case).

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_cancel=>is_authoritative_date_valid(
          im_ack_date    = ls_case-ack_date
          im_cancel_date = ls_case-cancel_date
        )
        exp = ls_case-expected
        msg = ls_case-description
      ).

    ENDLOOP.

  ENDMETHOD.

ENDCLASS.
