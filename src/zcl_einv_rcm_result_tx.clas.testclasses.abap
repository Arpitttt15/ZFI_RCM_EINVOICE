
CLASS ltc_result_tx DEFINITION DEFERRED.
CLASS ltc_rap_result_save DEFINITION DEFERRED.
CLASS ltc_rap_claim_context DEFINITION DEFERRED.

CLASS zcl_einv_rcm_result_tx DEFINITION
  LOCAL FRIENDS ltc_result_tx
                ltc_rap_result_save
                ltc_rap_claim_context.


CLASS ltc_result_tx DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CLASS-DATA go_environment
      TYPE REF TO if_osql_test_environment.

    DATA ms_request TYPE zi_einv_rcm_req.

    CONSTANTS gc_irn TYPE string VALUE
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'.

    CLASS-METHODS:
      class_setup,
      class_teardown.

    METHODS:
      setup,
      teardown.

    "==================================================
    " Existing six verified tests
    "==================================================
    METHODS:
      test_success         FOR TESTING,
      test_rejection       FOR TESTING,
      test_unknown         FOR TESTING,
      test_duplicate       FOR TESTING,
      test_partial_failure FOR TESTING,
      test_provider_errors FOR TESTING.

    "==================================================
    " New productive persistence tests
    "==================================================
    METHODS:
      test_prod_success_write  FOR TESTING,
      test_prod_mapping_guards FOR TESTING,
      test_prod_disabled       FOR TESTING.

    "==================================================
    " Common test helper methods
    "==================================================
    METHODS get_mapping
      IMPORTING
        iv_outcome        TYPE c
      RETURNING
        VALUE(rs_mapping) TYPE
          zcl_einv_rcm_result_map=>ty_mapping.

    METHODS test_generation_re_vi FOR TESTING.
    METHODS test_recovery_keeps_log FOR TESTING.

    METHODS get_prod_mapping
      IMPORTING
        is_request        TYPE zi_einv_rcm_req
      RETURNING
        VALUE(rs_mapping) TYPE
          zcl_einv_rcm_result_map=>ty_mapping.

    METHODS assert_counts
      IMPORTING
        iv_irn_count TYPE i
        iv_log_count TYPE i.

    METHODS:
      test_rr_vn_outcomes FOR TESTING,
      test_rr_vn_guards   FOR TESTING.

ENDCLASS.


CLASS ltc_result_tx IMPLEMENTATION.

  METHOD class_setup.

    "==================================================
    " Create isolated SQL test environment
    "==================================================
    go_environment =
      cl_osql_test_environment=>create(
        i_dependency_list = VALUE #(
          ( 'ZEI_INVREFNUM' )
          ( 'ZTSD_EI_LOG' )
        )
      ).

  ENDMETHOD.


  METHOD class_teardown.

    IF go_environment IS BOUND.

      go_environment->destroy( ).
      CLEAR go_environment.

    ENDIF.

  ENDMETHOD.


  METHOD setup.

    cl_abap_unit_assert=>assert_bound(
      act = go_environment
    ).

    go_environment->clear_doubles( ).

    "==================================================
    " Initialize existing simulation fixture
    "==================================================
    ms_request = VALUE #(
      companycode        = '1000'
      accountingdocument = '5100000040'
      fiscalyear         = '2026'
      documenttype       = 'RE'
      businessplace      = '1027'
      recipientgstin     = '27AACCM1261A1Z3'
      selfinvoicenumber  = '5100000040100026'
      selfinvoicedate    = '20260504'
      processingmode     = 'T'
      requeststatus      = 'SIMULATED'
      attemptcount       = 0
    ).

  ENDMETHOD.


  METHOD teardown.

    zcl_einv_rcm_result_tx=>clear_rap_dispatch_context( ).

    IF go_environment IS BOUND.

      go_environment->clear_doubles( ).

    ENDIF.

  ENDMETHOD.


  METHOD get_mapping.

    DATA:
      lv_http_code TYPE i VALUE 200,
      lv_response  TYPE string.

    "==================================================
    " Prepare mock provider response
    "==================================================
    CASE iv_outcome.

      WHEN 'S'.

        lv_response =
          `{"document_status":"SUCCESS",` &&
          `"govt_response":{"Success":"Y","Data":{` &&
          `"Irn":"` && gc_irn && `",` &&
          `"AckNo":123456789012345,` &&
          `"AckDt":"2026-12-01 15:30:00",` &&
          `"Status":"ACT",` &&
          `"SignedInvoice":"MOCK_SIGNED_INVOICE",` &&
          `"SignedQRCode":"MOCK_SIGNED_QR_CODE"` &&
          `}}}`.

      WHEN 'E'.

        lv_response =
          `{"document_status":"FAILED",` &&
          `"govt_response":{"Success":"N"},` &&
          `"error_response":{` &&
          `"code":"VALIDATION_ERROR",` &&
          `"message":"Mock GST validation rejection"` &&
          `}}`.

      WHEN 'U'.

        lv_http_code = 0.
        CLEAR lv_response.

      WHEN OTHERS.

        cl_abap_unit_assert=>fail(
          msg = 'Unsupported test outcome.'
        ).

        RETURN.

    ENDCASE.

    "==================================================
    " Execute verified mock response mapper
    "==================================================
    rs_mapping =
      zcl_einv_rcm_result_map=>map_mock_response(
        is_request   = ms_request
        im_http_code = lv_http_code
        im_response  = lv_response
      ).

    cl_abap_unit_assert=>assert_equals(
      act = rs_mapping-valid
      exp = abap_true
      msg = rs_mapping-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = rs_mapping-outcome
      exp = iv_outcome
    ).

  ENDMETHOD.


  METHOD get_prod_mapping.

    "==================================================
    " Synthetic productive-format provider response
    "
    " No actual HTTP execution.
    "==================================================
    DATA(lv_response) =
      `{"document_status":"SUCCESS",` &&
      `"govt_response":{"Success":"Y","Data":{` &&
      `"Irn":"` && gc_irn && `",` &&
      `"AckNo":123456789012345,` &&
      `"AckDt":"2026-12-03 15:30:00",` &&
      `"Status":"ACT",` &&
      `"SignedInvoice":"UNIT_TEST_SIGNED_INVOICE",` &&
      `"SignedQRCode":"UNIT_TEST_SIGNED_QR_CODE"` &&
      `}}}`.

    rs_mapping =
      zcl_einv_rcm_result_map=>map_provider_response(
        is_request = is_request
        is_http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  = lv_response
        )
      ).

    cl_abap_unit_assert=>assert_equals(
      act = rs_mapping-valid
      exp = abap_true
      msg = rs_mapping-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = rs_mapping-outcome
      exp = 'S'
      msg = rs_mapping-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = rs_mapping-has_irn
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = rs_mapping-has_log
      exp = abap_true
    ).

  ENDMETHOD.


  METHOD assert_counts.

    "==================================================
    " Verify IRN records in SQL test double
    "==================================================
    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @ms_request-companycode
        AND docno    = @ms_request-accountingdocument
        AND doc_year = @ms_request-fiscalyear
        AND doc_type = @ms_request-documenttype
      INTO @DATA(lv_irn_count).

    "==================================================
    " Verify log records in SQL test double
    "==================================================
    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @ms_request-companycode
        AND docno    = @ms_request-accountingdocument
        AND doc_year = @ms_request-fiscalyear
        AND doc_type = @ms_request-documenttype
      INTO @DATA(lv_log_count).

    cl_abap_unit_assert=>assert_equals(
      act = lv_irn_count
      exp = iv_irn_count
      msg = 'Unexpected IRN record count.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lv_log_count
      exp = iv_log_count
      msg = 'Unexpected processing log record count.'
    ).

  ENDMETHOD.


  METHOD test_success.

    "==================================================
    " TEST 01 - Successful mock IRN response
    "==================================================
    DATA(ls_mapping) =
      get_mapping( iv_outcome = 'S' ).

    DATA(ls_result) =
      zcl_einv_rcm_result_tx=>persist_mock(
        is_request = ms_request
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-success
      exp = abap_true
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn_written
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-log_written
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-rollback_required
      exp = abap_false
    ).

    assert_counts(
      iv_irn_count = 1
      iv_log_count = 1
    ).

  ENDMETHOD.


  METHOD test_rejection.

    "==================================================
    " TEST 02 - Confirmed business rejection
    "==================================================
    DATA(ls_mapping) =
      get_mapping( iv_outcome = 'E' ).

    DATA(ls_result) =
      zcl_einv_rcm_result_tx=>persist_mock(
        is_request = ms_request
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-success
      exp = abap_true
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn_written
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-log_written
      exp = abap_true
    ).

    assert_counts(
      iv_irn_count = 0
      iv_log_count = 1
    ).

  ENDMETHOD.


  METHOD test_unknown.

    "==================================================
    " TEST 03 - Unknown response / connection timeout
    "==================================================
    DATA(ls_mapping) =
      get_mapping( iv_outcome = 'U' ).

    DATA(ls_result) =
      zcl_einv_rcm_result_tx=>persist_mock(
        is_request = ms_request
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-success
      exp = abap_true
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn_written
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-log_written
      exp = abap_true
    ).

    assert_counts(
      iv_irn_count = 0
      iv_log_count = 1
    ).

  ENDMETHOD.


  METHOD test_duplicate.

    "==================================================
    " TEST 04 - Duplicate IRN protection
    "==================================================
    DATA(ls_mapping) =
      get_mapping( iv_outcome = 'S' ).

    "First persistence attempt
    DATA(ls_first) =
      zcl_einv_rcm_result_tx=>persist_mock(
        is_request = ms_request
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_first-success
      exp = abap_true
      msg = ls_first-message
    ).

    "Second persistence attempt must be rejected
    DATA(ls_second) =
      zcl_einv_rcm_result_tx=>persist_mock(
        is_request = ms_request
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_second-success
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_second-rollback_required
      exp = abap_false
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_second-message
      exp = `Existing IRN record found.`
    ).

    assert_counts(
      iv_irn_count = 1
      iv_log_count = 1
    ).

  ENDMETHOD.


  METHOD test_partial_failure.

    "==================================================
    " TEST 05 - Partial database write failure
    "==================================================
    DATA(ls_mapping) =
      get_mapping( iv_outcome = 'S' ).

    "Prepare duplicate log record in SQL test double
    DATA lt_existing_log TYPE STANDARD TABLE OF
      ztsd_ei_log WITH EMPTY KEY.

    lt_existing_log = VALUE #(
      ( ls_mapping-log_row )
    ).

    go_environment->insert_test_data(
      lt_existing_log
    ).

    assert_counts(
      iv_irn_count = 0
      iv_log_count = 1
    ).

    "Deliberately bypass duplicate precheck.
    "Permitted only within this isolated unit test.
    DATA(ls_result) =
      zcl_einv_rcm_result_tx=>write_rows(
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-success
      exp = abap_false
      msg = 'Partial write must not report success.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn_written
      exp = abap_true
      msg = 'Initial IRN insertion should succeed.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-log_written
      exp = abap_false
      msg = 'Duplicate log insertion should fail.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-rollback_required
      exp = abap_true
      msg = 'Rollback must be requested.'
    ).

    "Verify partial write before rollback
    assert_counts(
      iv_irn_count = 1
      iv_log_count = 1
    ).

    "Direct SQL rollback; no EML modification here.
    ROLLBACK WORK.

    "Verify rollback without clearing test doubles
    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @ms_request-companycode
        AND docno    = @ms_request-accountingdocument
        AND doc_year = @ms_request-fiscalyear
        AND doc_type = @ms_request-documenttype
      INTO @DATA(lv_irn_count).

    cl_abap_unit_assert=>assert_equals(
      act = lv_irn_count
      exp = 0
      msg = 'Partial IRN write was not rolled back.'
    ).

  ENDMETHOD.


  METHOD test_provider_errors.

    "==================================================
    " TEST 06 - Provider error classification
    "==================================================
    TYPES:
      BEGIN OF ty_case,
        name     TYPE string,
        http     TYPE i,
        body     TYPE string,
        expected TYPE c LENGTH 1,
        code     TYPE string,
      END OF ty_case,

      tt_cases TYPE STANDARD TABLE OF
        ty_case WITH EMPTY KEY.

    DATA(lt_cases) = VALUE tt_cases(

      "Known GST validation rejection
      (
        name = 'GST validation rejection'
        http = 200
        body =
          `{"Status":0,"ErrorDetails":[{` &&
          `"ErrorCode":"2211",` &&
          `"ErrorMessage":"Supplier and recipient GSTIN ` &&
          `should not be the same."}],` &&
          `"Data":null,"InfoDtls":null}`
        expected = 'E'
        code     = '2211'
      )

      "Multiple recognized GST validation errors
      (
        name = 'Multiple GST validation errors'
        http = 200
        body =
          `{"Status":0,"ErrorDetails":[` &&
          `{"ErrorCode":"2235",` &&
          `"ErrorMessage":"IGST amount mismatch"},` &&
          `{"ErrorCode":"2239",` &&
          `"ErrorMessage":"UQC missing"}],` &&
          `"Data":null,"InfoDtls":null}`
        expected = 'E'
        code     = '2235,2239'
      )

      "Unclassified application error
      (
        name = 'Application error'
        http = 200
        body =
          `{"Status":0,"ErrorDetails":[{` &&
          `"ErrorCode":"5002",` &&
          `"ErrorMessage":"Application error"}],` &&
          `"Data":null,"InfoDtls":null}`
        expected = 'U'
        code     = '5002'
      )

      "Authentication failure
      (
        name = 'Authentication failure'
        http = 401
        body =
          `{"detail":` &&
          `"Authentication credentials were not provided."}`
        expected = 'U'
        code     = 'AUTHENTICATION'
      )

      "Gateway timeout
      (
        name = 'Gateway timeout'
        http = 504
        body =
          `<html><body>504 Gateway Time-out</body></html>`
        expected = 'U'
        code     = 'HTTP_504'
      )

      "Connection failure
      (
        name     = 'No HTTP response'
        http     = 0
        expected = 'U'
        code     = 'NO_RESPONSE'
      )

      "Unverified alternate success response
      (
        name = 'Unverified success'
        http = 200
        body =
          `{"Status":1,"Data":{"Irn":"UNVERIFIED"}}`
        expected = 'U'
        code     = 'UNVERIFIED_RESPONSE'
      )

    ).

    DATA(ls_request) = ms_request.

    ls_request-processingmode = 'P'.
    ls_request-requeststatus  = 'PROCESSING'.
    ls_request-attemptcount   = 1.

    LOOP AT lt_cases INTO DATA(ls_case).

      "------------------------------------------------
      " Verify provider response parser
      "------------------------------------------------
      DATA(ls_response) =
        zcl_einv_rcm_response=>parse_provider_response(
          im_http_code = ls_case-http
          im_response  = ls_case-body
        ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_response-outcome
        exp = ls_case-expected
        msg = |PARSER: { ls_case-name }; | &&
              |Code: { ls_response-error_code }; | &&
              |{ ls_response-message }|
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_response-irn
        msg = ls_case-name
      ).

      "------------------------------------------------
      " Verify productive result mapper
      "------------------------------------------------
      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>map_provider_response(
          is_request = ls_request
          is_http = VALUE #(
            status         = 'R'
            post_attempted = abap_true
            http_code      = ls_case-http
            response_body  = ls_case-body
          )
        ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-valid
        exp = abap_true
        msg = ls_mapping-message
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-outcome
        exp = ls_case-expected
        msg = |MAPPER: { ls_case-name }; | &&
              |{ ls_mapping-message }|
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_irn
        exp = abap_false
        msg = ls_case-name
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_log
        exp = abap_true
        msg = ls_case-name
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_mapping-irn_row
        msg = ls_case-name
      ).

      IF ls_case-expected = 'E'.

        cl_abap_unit_assert=>assert_equals(
          act = ls_mapping-log_row-status
          exp = `IRN Rejected`
        ).

      ELSE.

        cl_abap_unit_assert=>assert_equals(
          act = ls_mapping-log_row-status
          exp = `IRN Outcome Unknown`
        ).

      ENDIF.

      cl_abap_unit_assert=>assert_equals(
        act = xsdbool(
          ls_mapping-log_row-message CS ls_case-code
        )
        exp = abap_true
        msg = ls_case-name
      ).

    ENDLOOP.

    "Parser and mapper must not persist records
    assert_counts(
      iv_irn_count = 0
      iv_log_count = 0
    ).

  ENDMETHOD.


  METHOD test_prod_success_write.

    "==================================================
    " TEST 07 - Productive-format IRN persistence
    "
    " All database writes use SQL test doubles.
    "==================================================

    cl_abap_unit_assert=>assert_bound(
      act = go_environment
    ).

    assert_counts(
      iv_irn_count = 0
      iv_log_count = 0
    ).

    "--------------------------------------------------
    " STEP 01 - Prepare productive request in memory
    "--------------------------------------------------
    DATA(ls_request) = ms_request.

    ls_request-processingmode = 'P'.
    ls_request-requeststatus  = 'PROCESSING'.
    ls_request-attemptcount   = 1.

    "--------------------------------------------------
    " STEP 02 - Prepare productive-format mapping
    "--------------------------------------------------
    DATA(ls_mapping) =
      get_prod_mapping(
        is_request = ls_request
      ).

    "--------------------------------------------------
    " STEP 03 - Validate productive SUCCESS mapping
    "--------------------------------------------------
    DATA(lv_status) =
      zcl_einv_rcm_result_tx=>get_prod_mapping_status(
        is_request = ls_request
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = lv_status
      exp = 'SUCCESS'
      msg = 'Productive SUCCESS mapping was not accepted.'
    ).

    "--------------------------------------------------
    " STEP 04 - Execute existing database writer
    "
    " SQL operations redirected to test doubles.
    "--------------------------------------------------
    DATA(ls_result) =
      zcl_einv_rcm_result_tx=>write_rows(
        is_mapping = ls_mapping
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-success
      exp = abap_true
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-irn_written
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-log_written
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-rollback_required
      exp = abap_false
    ).

    "--------------------------------------------------
    " STEP 05 - Verify persisted record counts
    "--------------------------------------------------
    assert_counts(
      iv_irn_count = 1
      iv_log_count = 1
    ).

    "--------------------------------------------------
    " STEP 06 - Verify persisted IRN record
    "--------------------------------------------------
    SELECT SINGLE *
      FROM zei_invrefnum
      WHERE bukrs    = @ls_request-companycode
        AND docno    = @ls_request-accountingdocument
        AND doc_year = @ls_request-fiscalyear
        AND doc_type = @ls_request-documenttype
      INTO @DATA(ls_irn).

    cl_abap_unit_assert=>assert_equals(
      act = sy-subrc
      exp = 0
      msg = 'IRN record not found in test double.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-bukrs
      exp = ls_request-companycode
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-docno
      exp = ls_request-accountingdocument
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-doc_year
      exp = ls_request-fiscalyear
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-doc_type
      exp = ls_request-documenttype
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-bupla
      exp = ls_request-businessplace
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-odn
      exp = ls_request-selfinvoicenumber
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-odn_date
      exp = ls_request-selfinvoicedate
    ).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_irn-irn )
      exp = gc_irn
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-irn_status
      exp = 'ACT'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_irn-ack_no )
      exp = '123456789012345'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_irn-ack_date )
      exp = '2026-12-03 15:30:00'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-signed_inv
      exp = 'UNIT_TEST_SIGNED_INVOICE'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_irn-signed_qrcode
      exp = 'UNIT_TEST_SIGNED_QR_CODE'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_irn-cancel_date
    ).

    "--------------------------------------------------
    " STEP 07 - Verify persisted processing log
    "--------------------------------------------------
    SELECT SINGLE *
      FROM ztsd_ei_log
      WHERE bukrs    = @ls_request-companycode
        AND docno    = @ls_request-accountingdocument
        AND doc_year = @ls_request-fiscalyear
        AND doc_type = @ls_request-documenttype
      INTO @DATA(ls_log).

    cl_abap_unit_assert=>assert_equals(
      act = sy-subrc
      exp = 0
      msg = 'Processing log not found in test double.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_log-method
      exp = 'GENERATE_IRN'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_log-status
      exp = 'IRN Generated Successfully'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_log-message
      exp = ls_mapping-log_row-message
    ).

    "No actual HTTP execution.
    "No permanent business records.
    "Test doubles cleared by TEARDOWN.

  ENDMETHOD.


  METHOD test_generation_re_vi.

    TYPES ty_document_types TYPE STANDARD TABLE OF zei_invrefnum-doc_type
      WITH EMPTY KEY.

    DATA(lt_types) = VALUE ty_document_types( ( 'RE' ) ( 'VI' ) ).
    DATA(ls_request) = ms_request.
    ls_request-processingmode = 'P'.
    ls_request-requeststatus = 'PROCESSING'.
    ls_request-attemptcount = 1.

    LOOP AT lt_types INTO DATA(lv_type).
      ls_request-documenttype = lv_type.
      DATA(ls_mapping) = get_prod_mapping( is_request = ls_request ).

      cl_abap_unit_assert=>assert_equals(
        exp = lv_type
        act = ls_mapping-irn_row-doc_type
      ).
      cl_abap_unit_assert=>assert_equals(
        exp = 'SUCCESS'
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ls_request
                is_mapping = ls_mapping
              )
      ).

      ls_request-documenttype = 'SA'.
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ls_request
                is_mapping = ls_mapping
              )
      ).
    ENDLOOP.

  ENDMETHOD.


  METHOD test_recovery_keeps_log.

    DATA lt_log TYPE STANDARD TABLE OF ztsd_ei_log WITH EMPTY KEY.
    DATA(ls_request) = ms_request.
    ls_request-documenttype = 'VI'.
    ls_request-processingmode = 'P'.
    ls_request-requeststatus = 'PROCESSING'.
    ls_request-attemptcount = 1.
    DATA(ls_mapping) = get_prod_mapping( is_request = ls_request ).

    DATA(ls_original_log) = ls_mapping-log_row.
    ls_original_log-status = 'IRN Outcome Unknown'.
    ls_original_log-message = 'Initial provider outcome unknown.'.
    APPEND ls_original_log TO lt_log.
    go_environment->insert_test_data( i_data = lt_log i_client = sy-mandt ).

    ls_mapping-log_row-message =
      'Initial provider outcome unknown. [RECOVER_IRN TEST] SUCCESS'.

    "Exercise the existing writer against SQL doubles only.
    zcl_einv_rcm_result_tx=>gv_rap_dispatch = abap_true.
    SELECT SINGLE *
      FROM ztsd_ei_log
      WHERE bukrs = @ls_request-companycode
        AND docno = @ls_request-accountingdocument
        AND doc_year = @ls_request-fiscalyear
        AND doc_type = @ls_request-documenttype
      INTO @zcl_einv_rcm_result_tx=>gs_recovery_log.
    zcl_einv_rcm_result_tx=>gs_worker_final = ls_request.
    zcl_einv_rcm_result_tx=>gs_worker_mapping = ls_mapping.
    zcl_einv_rcm_result_tx=>gv_result_ready = abap_true.

    DATA(ls_result) = zcl_einv_rcm_result_tx=>write_rows( is_mapping = ls_mapping ).
    cl_abap_unit_assert=>assert_equals( exp = abap_true act = ls_result-success ).

    SELECT * FROM ztsd_ei_log INTO TABLE @DATA(lt_saved_log).
    cl_abap_unit_assert=>assert_equals( exp = 1 act = lines( lt_saved_log ) ).
    cl_abap_unit_assert=>assert_equals(
      exp = ls_original_log-status
      act = lt_saved_log[ 1 ]-status
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = ls_original_log-erdat
      act = lt_saved_log[ 1 ]-erdat
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = ls_mapping-log_row-message
      act = lt_saved_log[ 1 ]-message
    ).

    ls_request-requeststatus = 'SUCCESS'.
    cl_abap_unit_assert=>assert_equals(
      exp = abap_true
      act = zcl_einv_rcm_result_tx=>has_verified_saved_irn(
              is_request = ls_request
              it_log = lt_saved_log
            )
    ).

    DATA(ls_repeat) = zcl_einv_rcm_result_tx=>write_rows( is_mapping = ls_mapping ).
    cl_abap_unit_assert=>assert_initial( act = ls_repeat-success ).
    cl_abap_unit_assert=>assert_initial( act = ls_repeat-irn_written ).

  ENDMETHOD.

  METHOD test_prod_mapping_guards.

    "==================================================
    " TEST 08 - Productive mapping safeguards
    "==================================================
    DATA(ls_request) = ms_request.

    ls_request-processingmode = 'P'.
    ls_request-requeststatus  = 'PROCESSING'.
    ls_request-attemptcount   = 1.

    DATA(ls_mapping) =
      get_prod_mapping(
        is_request = ls_request
      ).

    "--------------------------------------------------
    " CASE 01 - Valid productive SUCCESS mapping
    "--------------------------------------------------
    cl_abap_unit_assert=>assert_equals(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_mapping
        )
      exp = 'SUCCESS'
      msg = 'Valid productive mapping rejected.'
    ).

    "--------------------------------------------------
    " CASE 02 - Incorrect accounting document
    "--------------------------------------------------
    DATA(ls_invalid) = ls_mapping.

    ls_invalid-irn_row-docno = '9999999999'.

    cl_abap_unit_assert=>assert_initial(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      msg = 'Incorrect accounting document was accepted.'
    ).

    "--------------------------------------------------
    " CASE 03 - Missing IRN on successful response
    "--------------------------------------------------
    ls_invalid = ls_mapping.

    ls_invalid-has_irn = abap_false.
    CLEAR ls_invalid-irn_row.

    cl_abap_unit_assert=>assert_initial(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      msg = 'Success without IRN was accepted.'
    ).

    "--------------------------------------------------
    " CASE 04 - Incorrect self-invoice number
    "--------------------------------------------------
    ls_invalid = ls_mapping.

    ls_invalid-irn_row-odn = 'INVALID_ODN'.

    cl_abap_unit_assert=>assert_initial(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      msg = 'Incorrect self-invoice number was accepted.'
    ).

    "--------------------------------------------------
    " CASE 05 - Mock IRN response
    "--------------------------------------------------
    ls_invalid = ls_mapping.

    ls_invalid-irn_row-signed_inv =
      'MOCK_SIGNED_INVOICE'.

    cl_abap_unit_assert=>assert_initial(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      msg = 'Mock IRN response was accepted.'
    ).

    "--------------------------------------------------
    " CASE 06 - Unknown outcome containing an IRN
    "--------------------------------------------------
    ls_invalid = ls_mapping.

    ls_invalid-outcome = 'U'.

    ls_invalid-log_row-status =
      'IRN Outcome Unknown'.

    cl_abap_unit_assert=>assert_initial(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      msg = 'Unknown outcome containing IRN was accepted.'
    ).

    "--------------------------------------------------
    " CASE 07 - Valid unknown outcome
    "--------------------------------------------------
    ls_invalid-has_irn = abap_false.

    CLEAR ls_invalid-irn_row.

    cl_abap_unit_assert=>assert_equals(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      exp = 'UNKNOWN'
      msg = 'Valid unknown outcome was rejected.'
    ).

    "--------------------------------------------------
    " CASE 08 - Valid rejection
    "--------------------------------------------------
    ls_invalid-outcome = 'E'.

    ls_invalid-log_row-status =
      'IRN Rejected'.

    cl_abap_unit_assert=>assert_equals(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      exp = 'REJECTED'
      msg = 'Valid rejection was not accepted.'
    ).

    "--------------------------------------------------
    " CASE 09 - Valid preparation failure
    "--------------------------------------------------
    ls_invalid-log_row-status =
      'IRN Preparation Failed'.

    cl_abap_unit_assert=>assert_equals(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_invalid
        )
      exp = 'PREP_ERROR'
      msg = 'Valid preparation failure was rejected.'
    ).

    "--------------------------------------------------
    " CASE 10 - Simulation request must be rejected
    "--------------------------------------------------
    ls_request-processingmode = 'T'.

    cl_abap_unit_assert=>assert_initial(
      act =
        zcl_einv_rcm_result_tx=>get_prod_mapping_status(
          is_request = ls_request
          is_mapping = ls_mapping
        )
      msg = 'Simulation request accepted as productive.'
    ).

    "--------------------------------------------------
    " No database writes expected from validations
    "--------------------------------------------------
    assert_counts(
      iv_irn_count = 0
      iv_log_count = 0
    ).

  ENDMETHOD.


  METHOD test_prod_disabled.

    "==================================================
    " TEST 09 - Productive safety switch
    "
    " Never invoke worker if productive staging
    " switch is enabled.
    "==================================================
    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false.

      cl_abap_unit_assert=>fail(
        msg = 'Productive safety switch must be disabled.'
      ).

      RETURN.

    ENDIF.

    "Use synthetic document identity
    DATA(ls_result) =
      zcl_einv_rcm_result_tx=>run_productive(
        im_bukrs = 'TST0'
        im_docno = '9999999999'
        im_year  = '2099'
        im_type  = 'RE'
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-request_status
      exp = 'BLOCKED'
      msg = ls_result-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-claim_committed
      exp = abap_false
      msg = 'Processing claim must not be committed.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-post_attempted
      exp = abap_false
      msg = 'HTTP POST must not be attempted.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_result-result_committed
      exp = abap_false
      msg = 'Result must not be committed.'
    ).

    "Verify no IRN or log writes for the fixture
    assert_counts(
      iv_irn_count = 0
      iv_log_count = 0
    ).

    "Verify no IRN or log writes for synthetic identity
    ms_request-companycode        = 'TST0'.
    ms_request-accountingdocument = '9999999999'.
    ms_request-fiscalyear         = '2099'.
    ms_request-documenttype       = 'RE'.

    assert_counts(
      iv_irn_count = 0
      iv_log_count = 0
    ).

  ENDMETHOD.

  METHOD test_rr_vn_outcomes.

    TYPES:
      tt_doc_types TYPE STANDARD TABLE OF
        zei_invrefnum-doc_type WITH EMPTY KEY,

      BEGIN OF ty_case,
        terminal_status TYPE zteinv_rcm_req-req_status,
        log_status      TYPE string,
        irn_count       TYPE i,
        http            TYPE zcl_einv_rcm=>ty_http_result,
      END OF ty_case,

      tt_cases TYPE STANDARD TABLE OF
        ty_case WITH EMPTY KEY.

    cl_abap_unit_assert=>assert_bound(
      act = go_environment
    ).

    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm_request=>is_productive_enabled( )
    ).

    cl_abap_unit_assert=>assert_false(
      act = zcl_einv_rcm=>is_live_irn_enabled( )
    ).

    DATA(lt_types) = VALUE tt_doc_types(
      ( 'RR' )
      ( 'VN' )
    ).

    DATA(lt_cases) = VALUE tt_cases(

      "Successful provider response
      (
        terminal_status = 'SUCCESS'
        log_status      = 'IRN Generated Successfully'
        irn_count       = 1

        http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  =
            `{"document_status":"SUCCESS",` &&
            `"govt_response":{"Success":"Y","Data":{` &&
            `"Irn":"` && gc_irn && `",` &&
            `"AckNo":123456789012345,` &&
            `"AckDt":"2099-01-01 12:00:00",` &&
            `"Status":"ACT",` &&
            `"SignedInvoice":"UNIT_TEST_SIGNED_INVOICE",` &&
            `"SignedQRCode":"UNIT_TEST_SIGNED_QR_CODE"}}}`
        )
      )

      "Confirmed business rejection
      (
        terminal_status = 'REJECTED'
        log_status      = 'IRN Rejected'
        irn_count       = 0

        http = VALUE #(
          status         = 'R'
          post_attempted = abap_true
          http_code      = 200
          response_body  =
            `{"Status":0,"ErrorDetails":[{` &&
            `"ErrorCode":"2211",` &&
            `"ErrorMessage":"Supplier and recipient GSTIN ` &&
            `should not be the same."}],` &&
            `"Data":null,"InfoDtls":null}`
        )
      )

      "Unknown outcome after submission
      (
        terminal_status = 'UNKNOWN'
        log_status      = 'IRN Outcome Unknown'
        irn_count       = 0

        http = VALUE #(
          status         = 'U'
          post_attempted = abap_true
        )
      )

      "Preparation failure before submission
      (
        terminal_status = 'PREP_ERROR'
        log_status      = 'IRN Preparation Failed'
        irn_count       = 0

        http = VALUE #(
          post_attempted = abap_false
        )
      )
    ).

    LOOP AT lt_types INTO DATA(lv_type).

      ms_request-companycode        = 'TST0'.
      ms_request-accountingdocument = '9999999999'.
      ms_request-fiscalyear         = '2099'.
      ms_request-documenttype       = lv_type.
      ms_request-businessplace      = 'TEST'.
      ms_request-recipientgstin      = '27AAAAA0000A1Z5'.
      ms_request-selfinvoicenumber   = |TST-{ lv_type }-0001|.
      ms_request-selfinvoicedate     = '20990101'.
      ms_request-processingmode     = 'P'.
      ms_request-requeststatus      = 'PROCESSING'.
      ms_request-attemptcount       = 1.

      LOOP AT lt_cases INTO DATA(ls_case).

        DATA(lv_case) =
          |{ lv_type } / { ls_case-terminal_status }|.

        zcl_einv_rcm_result_tx=>clear_worker_context( ).

        go_environment->clear_doubles( ).

        assert_counts(
          iv_irn_count = 0
          iv_log_count = 0
        ).

        "Prepare actual transaction mapping.
        "No HTTP execution and no productive authorization.

        zcl_einv_rcm_result_tx=>gs_worker_before = ms_request.

        cl_abap_unit_assert=>assert_equals(
          act = zcl_einv_rcm_result_tx=>prepare_rap_result(
                  is_http     = ls_case-http
                  iv_recovery = abap_false )
          exp = abap_true
          msg = lv_case
        ).

        DATA(ls_mapping) =
          zcl_einv_rcm_result_tx=>gs_worker_mapping.

        DATA(ls_final) =
          zcl_einv_rcm_result_tx=>gs_worker_final.

        cl_abap_unit_assert=>assert_equals(
          act = ls_final-requeststatus
          exp = ls_case-terminal_status
          msg = lv_case
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_final-documenttype
          exp = lv_type
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_mapping-log_row-doc_type
          exp = lv_type
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_mapping-log_row-status
          exp = ls_case-log_status
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_mapping-has_irn
          exp = xsdbool( ls_case-irn_count = 1 )
        ).

        "Preparation must not persist any result.

        assert_counts(
          iv_irn_count = 0
          iv_log_count = 0
        ).

        "Execute existing writer against SQL doubles only.

        DATA(ls_result) =
          zcl_einv_rcm_result_tx=>write_rows(
            is_mapping = ls_mapping
          ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_result-success
          exp = abap_true
          msg = ls_result-message
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_result-log_written
          exp = abap_true
        ).

        cl_abap_unit_assert=>assert_equals(
          act = ls_result-irn_written
          exp = xsdbool( ls_case-irn_count = 1 )
        ).

        cl_abap_unit_assert=>assert_false(
          act = ls_result-rollback_required
        ).

        assert_counts(
          iv_irn_count = ls_case-irn_count
          iv_log_count = 1
        ).

        SELECT *
          FROM ztsd_ei_log
          WHERE bukrs    = @ms_request-companycode
            AND docno    = @ms_request-accountingdocument
            AND doc_year = @ms_request-fiscalyear
            AND doc_type = @ms_request-documenttype
          INTO TABLE @DATA(lt_log).

        cl_abap_unit_assert=>assert_equals(
          act = lines( lt_log )
          exp = 1
        ).

        cl_abap_unit_assert=>assert_equals(
          act = lt_log[ 1 ]-status
          exp = ls_case-log_status
        ).

        cl_abap_unit_assert=>assert_equals(
          act = lt_log[ 1 ]-message
          exp = ls_mapping-log_row-message
        ).

        IF ls_case-terminal_status = 'SUCCESS'.

          "Verify existing saved IRN reconciliation.

          cl_abap_unit_assert=>assert_equals(
            act = zcl_einv_rcm_result_tx=>has_verified_saved_irn(
                    is_request = ls_final
                    it_log     = lt_log )
            exp = abap_true
            msg = lv_case
          ).

          SELECT SINGLE irn
            FROM zei_invrefnum
            WHERE bukrs    = @ms_request-companycode
              AND docno    = @ms_request-accountingdocument
              AND doc_year = @ms_request-fiscalyear
              AND doc_type = @ms_request-documenttype
            INTO @DATA(lv_saved_irn).

          cl_abap_unit_assert=>assert_equals(
            act = CONV string( lv_saved_irn )
            exp = gc_irn
          ).

          "Reject reuse of the same IRN for another document.

          DATA(ls_other) = ms_request.

          ls_other-accountingdocument = '9999999998'.
          ls_other-selfinvoicenumber  = |TST-{ lv_type }-0002|.

          zcl_einv_rcm_result_tx=>gs_worker_before = ls_other.

          cl_abap_unit_assert=>assert_equals(
            act = zcl_einv_rcm_result_tx=>prepare_rap_result(
                    is_http     = ls_case-http
                    iv_recovery = abap_false )
            exp = abap_true
          ).

          cl_abap_unit_assert=>assert_equals(
            act = zcl_einv_rcm_result_tx=>gs_worker_final-requeststatus
            exp = 'UNKNOWN'
          ).

          cl_abap_unit_assert=>assert_initial(
            act = zcl_einv_rcm_result_tx=>gs_worker_mapping-irn_row
          ).

          assert_counts(
            iv_irn_count = 1
            iv_log_count = 1
          ).

        ELSE.

          cl_abap_unit_assert=>assert_initial(
            act = ls_mapping-irn_row
          ).

        ENDIF.

      ENDLOOP.

    ENDLOOP.

    zcl_einv_rcm_result_tx=>clear_worker_context( ).

  ENDMETHOD.


  METHOD test_rr_vn_guards.

    TYPES tt_doc_types TYPE STANDARD TABLE OF
      zei_invrefnum-doc_type WITH EMPTY KEY.

    DATA(lt_types) = VALUE tt_doc_types(
      ( 'RR' )
      ( 'VN' )
    ).

    ms_request-companycode        = 'TST0'.
    ms_request-accountingdocument = '9999999999'.
    ms_request-fiscalyear         = '2099'.
    ms_request-businessplace      = 'TEST'.
    ms_request-recipientgstin      = '27AAAAA0000A1Z5'.
    ms_request-selfinvoicedate     = '20990101'.
    ms_request-processingmode     = 'P'.
    ms_request-requeststatus      = 'PROCESSING'.
    ms_request-attemptcount       = 1.

    LOOP AT lt_types INTO DATA(lv_type).

      ms_request-documenttype = lv_type.
      ms_request-selfinvoicenumber = |TST-{ lv_type }-0001|.

      DATA(ls_mapping) = get_prod_mapping(
        is_request = ms_request
      ).

      "Correct productive mapping

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ms_request
                is_mapping = ls_mapping )
        exp = 'SUCCESS'
      ).

      "Incorrect IRN document type

      DATA(ls_invalid) = ls_mapping.
      ls_invalid-irn_row-doc_type = 'RE'.

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ms_request
                is_mapping = ls_invalid )
      ).

      "Incorrect log document type

      ls_invalid = ls_mapping.
      ls_invalid-log_row-doc_type = 'VI'.

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ms_request
                is_mapping = ls_invalid )
      ).

      "Unsupported type, even with matching identities

      DATA(ls_request) = ms_request.

      ls_request-documenttype     = 'SA'.
      ls_invalid                  = ls_mapping.
      ls_invalid-irn_row-doc_type = 'SA'.
      ls_invalid-log_row-doc_type = 'SA'.

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ls_request
                is_mapping = ls_invalid )
      ).

      "Blank document type

      CLEAR:
        ls_request-documenttype,
        ls_invalid-irn_row-doc_type,
        ls_invalid-log_row-doc_type.

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ls_request
                is_mapping = ls_invalid )
      ).

      "Preserve existing RE-only isolated RAP test scope.

      zcl_einv_rcm_result_tx=>gs_worker_key = ms_request.
      zcl_einv_rcm_result_tx=>gv_worker_running = abap_true.
      zcl_einv_rcm_result_tx=>gv_rap_test_active = abap_true.

      cl_abap_unit_assert=>assert_false(
        act = zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
                is_request = ms_request )
      ).

      zcl_einv_rcm_result_tx=>clear_worker_context( ).

      assert_counts(
        iv_irn_count = 0
        iv_log_count = 0
      ).

    ENDLOOP.

  ENDMETHOD.

ENDCLASS.




"======================================================
" RAP MANAGED AND ADDITIONAL SAVE INTEGRATION TESTS
"======================================================

CLASS ltc_rap_result_save DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PUBLIC SECTION.

    INTERFACES zif_einv_rcm_save_probe.

  PRIVATE SECTION.

    DATA:

      mo_cds        TYPE REF TO if_cds_test_environment,

      mo_sql        TYPE REF TO if_osql_test_environment,

      ms_mapping    TYPE
        zcl_einv_rcm_result_map=>ty_mapping,

      ms_result     TYPE
        zcl_einv_rcm_result_tx=>ty_result,

      mv_save_calls TYPE i.

    CONSTANTS:

      gc_bukrs TYPE bukrs
        VALUE 'TST0',

      gc_docno TYPE zei_j_1ig_docno
        VALUE '9999999999',

      gc_year  TYPE gjahr
        VALUE '2099',

      gc_type  TYPE zei_invrefnum-doc_type
        VALUE 'RE',

      gc_odn   TYPE string
        VALUE 'TST-RAP-0002',

      gc_json  TYPE string
        VALUE '{"simulation":true}',

      gc_irn   TYPE string
        VALUE
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'.

    METHODS:
      setup,
      teardown,
      test_combined_save     FOR TESTING,
      test_completed_request FOR TESTING.

    METHODS prepare_mapping.

    METHODS verify_isolation.

    METHODS assert_counts
      IMPORTING
        iv_request TYPE i
        iv_json    TYPE i
        iv_irn     TYPE i
        iv_log     TYPE i.

    METHODS test_prod_actions_blocked FOR TESTING.

    METHODS test_rap_claim_early_cleanup FOR TESTING.
    METHODS test_rap_claim_rollback FOR TESTING.
    METHODS test_orphan_payload_blocked FOR TESTING.

    METHODS stage_cleanup_fixture.
    METHODS seed_cleanup_marker.

    METHODS test_prod_rap_success FOR TESTING.

    METHODS test_prod_rap_rollback FOR TESTING.

    METHODS:
      test_prod_rap_rejected   FOR TESTING,
      test_prod_rap_unknown    FOR TESTING,
      test_prod_rap_prep_error FOR TESTING.

    METHODS run_prod_rap_outcome
      IMPORTING
        iv_status TYPE zteinv_rcm_req-req_status.

    METHODS prepare_prod_fixture
      IMPORTING
        im_supply      TYPE string
      RETURNING
        VALUE(rv_json) TYPE string.

ENDCLASS.


CLASS ltc_rap_result_save IMPLEMENTATION.

  METHOD setup.

    CLEAR zcl_einv_rcm_result_tx=>go_test_sink.

    CLEAR:
      ms_mapping,
      ms_result,
      mv_save_calls.

    "==================================================
    " Managed RAP persistence test doubles
    "==================================================

    mo_cds =
      cl_cds_test_environment=>create_for_multiple_cds(
        VALUE #(
          ( i_for_entity = 'ZI_EINV_RCM_REQ' )
          ( i_for_entity = 'ZI_EINV_RCM_REQ_PAYLOAD' )
        )
      ).

    mo_cds->enable_double_redirection( ).

    "==================================================
    " Additional save SQL test doubles
    "==================================================


    "==================================================
    " Isolated SQL dependencies
    "==================================================
    mo_sql =
      cl_osql_test_environment=>create(
        i_dependency_list = VALUE #(

          "Result persistence
          ( 'ZEI_INVREFNUM' )
          ( 'ZTSD_EI_LOG' )

          "Original RCM document data
          ( 'ZI_BILLING_INV_RCM' )
          ( 'ZI_EINV_RCM_ITEM' )
          ( 'ZI_EINV_RCM_ITEM_TAX' )

          "Supplier country
          ( 'I_SUPPLIER' )

          "Fallback document validation dependencies
          ( 'I_JOURNALENTRY' )
          ( 'ZI_EINV_RCM_AGG' )
          ( 'ZI_EINV_RCM_SUPPLIER' )
          ( 'ZI_EINV_RCM_GSTIN' )

        )
      ).


    cl_abap_unit_assert=>assert_bound(
      act = mo_cds
    ).

    cl_abap_unit_assert=>assert_bound(
      act = mo_sql
    ).

    mo_cds->clear_doubles( ).

    mo_sql->clear_doubles( ).

  ENDMETHOD.


  METHOD teardown.

    zcl_einv_rcm_result_tx=>clear_worker_context( ).
    zcl_einv_rcm_result_tx=>clear_worker_context( ).

    CLEAR zcl_einv_rcm_result_tx=>go_test_sink.

    ROLLBACK ENTITIES.

    zcl_einv_rcm_result_tx=>clear_completions( ).

    IF mo_sql IS BOUND.

      mo_sql->destroy( ).
      CLEAR mo_sql.

    ENDIF.

    IF mo_cds IS BOUND.

      mo_cds->destroy( ).
      CLEAR mo_cds.

    ENDIF.

  ENDMETHOD.


  METHOD prepare_mapping.

    "==================================================
    " Prepare verified simulation fixture
    "==================================================

    DATA(ls_fixture) = VALUE zi_einv_rcm_req(

      companycode        = '1000'
      accountingdocument = '5100000040'
      fiscalyear         = '2026'
      documenttype       = 'RE'
      businessplace      = '1027'
      recipientgstin     = '27AACCM1261A1Z3'
      selfinvoicenumber  = '5100000040100026'
      selfinvoicedate    = '20260504'
      processingmode     = 'T'
      requeststatus      = 'SIMULATED'
      attemptcount       = 0

    ).

    DATA(lv_response) =
      `{"document_status":"SUCCESS",` &&
      `"govt_response":{"Success":"Y","Data":{` &&
      `"Irn":"` && gc_irn && `",` &&
      `"AckNo":123456789012345,` &&
      `"AckDt":"2026-12-01 15:30:00",` &&
      `"Status":"ACT",` &&
      `"SignedInvoice":"MOCK_SIGNED_INVOICE",` &&
      `"SignedQRCode":"MOCK_SIGNED_QR_CODE"` &&
      `}}}`.

    ms_mapping =
      zcl_einv_rcm_result_map=>map_mock_response(
        is_request   = ls_fixture
        im_http_code = 200
        im_response  = lv_response
      ).

    cl_abap_unit_assert=>assert_equals(
      act = ms_mapping-valid
      exp = abap_true
      msg = ms_mapping-message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ms_mapping-has_irn
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ms_mapping-has_log
      exp = abap_true
    ).

    "==================================================
    " Replace identities with synthetic test keys
    "==================================================

    ms_mapping-irn_row-bukrs    = gc_bukrs.
    ms_mapping-irn_row-docno    = gc_docno.
    ms_mapping-irn_row-doc_year = gc_year.
    ms_mapping-irn_row-doc_type = gc_type.
    ms_mapping-irn_row-odn      = gc_odn.
    ms_mapping-irn_row-odn_date = '20990101'.
    ms_mapping-irn_row-bupla    = 'TEST'.

    ms_mapping-log_row-bukrs    = gc_bukrs.
    ms_mapping-log_row-docno    = gc_docno.
    ms_mapping-log_row-doc_year = gc_year.
    ms_mapping-log_row-doc_type = gc_type.

  ENDMETHOD.


  METHOD assert_counts.

    SELECT COUNT( * )
      FROM zteinv_rcm_req
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_request_count).

    SELECT COUNT( * )
      FROM ztsd_einv_json
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_json_count).

    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_irn_count).

    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_log_count).

    cl_abap_unit_assert=>assert_equals(
      act = lv_request_count
      exp = iv_request
      msg = 'Unexpected request record count.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lv_json_count
      exp = iv_json
      msg = 'Unexpected JSON record count.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lv_irn_count
      exp = iv_irn
      msg = 'Unexpected IRN record count.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lv_log_count
      exp = iv_log
      msg = 'Unexpected log record count.'
    ).

  ENDMETHOD.


  METHOD verify_isolation.

    DATA:

      lt_request TYPE STANDARD TABLE OF
        zteinv_rcm_req WITH EMPTY KEY,

      lt_json    TYPE STANDARD TABLE OF
        ztsd_einv_json WITH EMPTY KEY,

      lt_irn     TYPE STANDARD TABLE OF
        zei_invrefnum WITH EMPTY KEY,

      lt_log     TYPE STANDARD TABLE OF
        ztsd_ei_log WITH EMPTY KEY.

    "Verify initial isolated database state

    assert_counts(
      iv_request = 0
      iv_json    = 0
      iv_irn     = 0
      iv_log     = 0
    ).

    "Insert exclusively through test framework APIs

    lt_request = VALUE #(
      (
        client   = sy-mandt
        bukrs    = gc_bukrs
        docno    = gc_docno
        doc_year = gc_year
        doc_type = gc_type
      )
    ).

    lt_json = VALUE #(
      (
        client    = sy-mandt
        bukrs     = gc_bukrs
        docno     = gc_docno
        doc_year  = gc_year
        doc_type  = gc_type
        einv_json = gc_json
      )
    ).

    lt_irn = VALUE #(
      ( ms_mapping-irn_row )
    ).

    lt_log = VALUE #(
      ( ms_mapping-log_row )
    ).

    mo_cds->insert_test_data( lt_request ).

    mo_cds->insert_test_data( lt_json ).

    mo_sql->insert_test_data( lt_irn ).

    mo_sql->insert_test_data( lt_log ).

    "Verify all four tables are redirected

    assert_counts(
      iv_request = 1
      iv_json    = 1
      iv_irn     = 1
      iv_log     = 1
    ).

    mo_sql->clear_doubles( ).

    mo_cds->clear_doubles( ).

    assert_counts(
      iv_request = 0
      iv_json    = 0
      iv_irn     = 0
      iv_log     = 0
    ).

  ENDMETHOD.


  METHOD zif_einv_rcm_save_probe~on_save.

    DATA ls_mapping TYPE
      zcl_einv_rcm_result_map=>ty_mapping.

    ASSERT mo_cds IS BOUND.
    ASSERT mo_sql IS BOUND.

    CASE is_request-requeststatus.

      WHEN 'SIM_SUCCESS'
        OR 'SIM_REJECTED'
        OR 'SIM_UNKNOWN'.

        ASSERT is_request-companycode = '1000'.
        ASSERT is_request-accountingdocument = '5100000040'.
        ASSERT is_request-fiscalyear = '2026'.
        ASSERT is_request-documenttype = 'RE'.

        READ TABLE zcl_einv_rcm_result_tx=>gt_completions
          WITH TABLE KEY
            company_code =
              is_request-companycode
            accounting_document =
              is_request-accountingdocument
            fiscal_year =
              is_request-fiscalyear
            document_type =
              is_request-documenttype
          INTO DATA(ls_completion).

        ASSERT sy-subrc = 0.
        ASSERT ls_completion-request = is_request.
        ASSERT ls_completion-dispatched = abap_true.

        ls_mapping = ls_completion-mapping.

      WHEN OTHERS.

        "Original combined-save test fixture

        ASSERT is_request-companycode = gc_bukrs.
        ASSERT is_request-accountingdocument = gc_docno.
        ASSERT is_request-fiscalyear = gc_year.
        ASSERT is_request-documenttype = gc_type.

        ls_mapping = ms_mapping.

    ENDCASE.

    mv_save_calls = mv_save_calls + 1.

    ms_result =
      zcl_einv_rcm_result_tx=>write_rows(
        is_mapping = ls_mapping
      ).

    ASSERT ms_result-success = abap_true.
    ASSERT ms_result-rollback_required = abap_false.

  ENDMETHOD.


  METHOD test_combined_save.

    "==================================================
    " TEST 07 - Combined managed and additional save
    "==================================================

    prepare_mapping( ).

    verify_isolation( ).

    "Install private test adapter

    zcl_einv_rcm_result_tx=>go_test_sink = me.

    "==================================================
    " Create request and dependent JSON
    "==================================================

    MODIFY ENTITIES OF zi_einv_rcm_req
      ENTITY rcmrequest

      CREATE FIELDS (
        companycode
        accountingdocument
        fiscalyear
        documenttype
        businessplace
        recipientgstin
        selfinvoicenumber
        selfinvoicedate
        processingmode
        requeststatus
        attemptcount
        createdby
        creationdate
        creationtime
        changeddate
        changedtime
      )

      WITH VALUE #(
        (
          %cid = 'TEST_REQUEST_001'

          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type

          businessplace      = 'TEST'
          recipientgstin     = '27AACCM1261A1Z3'
          selfinvoicenumber  = gc_odn
          selfinvoicedate    = '20990101'

          processingmode = 'T'
          requeststatus  = 'SIMULATED'
          attemptcount   = 0

          createdby    = 'MOCK_TEST'
          creationdate = '20990101'
          creationtime = '120000'
          changeddate  = '20990101'
          changedtime  = '120000'
        )
      )

      CREATE BY \_payload
      FIELDS (
        creationdate
        creationtime
        jsonpayload
      )

      WITH VALUE #(
        (
          %cid_ref = 'TEST_REQUEST_001'

          %target = VALUE #(
            (
              %cid         = 'TEST_PAYLOAD_001'
              creationdate = '20990101'
              creationtime = '120000'
              jsonpayload  = gc_json
            )
          )
        )
      )

      MAPPED DATA(ls_mapped)
      FAILED DATA(ls_failed)
      REPORTED DATA(ls_reported).

    cl_abap_unit_assert=>assert_initial(
      act = ls_failed
      msg = 'Managed request creation failed.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lines( ls_mapped-rcmrequest )
      exp = 1
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lines( ls_mapped-requestpayload )
      exp = 1
    ).

    "Additional save must not run in interaction phase

    cl_abap_unit_assert=>assert_equals(
      act = mv_save_calls
      exp = 0
    ).

    "==================================================
    " Execute isolated RAP save sequence
    "==================================================

    seed_cleanup_marker( ).

    COMMIT ENTITIES
      RESPONSE OF zi_einv_rcm_req
      FAILED DATA(ls_save_failed)
      REPORTED DATA(ls_save_reported).

    DATA(lv_save_subrc) = sy-subrc.

    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>gs_rap_claim
      msg = 'Successful save must clear the RAP claim marker.'
    ).

    CLEAR zcl_einv_rcm_result_tx=>go_test_sink.

    cl_abap_unit_assert=>assert_equals(
      act = lv_save_subrc
      exp = 0
      msg = 'Combined RAP save failed.'
    ).

    cl_abap_unit_assert=>assert_initial(
      act = ls_save_failed
    ).

    "==================================================
    " Verify additional save execution
    "==================================================

    cl_abap_unit_assert=>assert_equals(
      act = mv_save_calls
      exp = 1
      msg = 'Additional save was not executed once.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ms_result-success
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ms_result-irn_written
      exp = abap_true
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ms_result-log_written
      exp = abap_true
    ).

    "Verify all four test-double records

    assert_counts(
      iv_request = 1
      iv_json    = 1
      iv_irn     = 1
      iv_log     = 1
    ).

    SELECT SINGLE einv_json
      FROM ztsd_einv_json
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_saved_json).

    cl_abap_unit_assert=>assert_equals(
      act = lv_saved_json
      exp = gc_json
    ).

    SELECT SINGLE irn
      FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_saved_irn).

    cl_abap_unit_assert=>assert_equals(
      act = CONV string( lv_saved_irn )
      exp = gc_irn
    ).

    SELECT SINGLE status
      FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_saved_status).

    cl_abap_unit_assert=>assert_equals(
      act = lv_saved_status
      exp = `MOCK_SUCCESS`
    ).

  ENDMETHOD.


  METHOD test_completed_request.

    "==================================================
    " TEST 08 - Complete simulation request lifecycle
    "==================================================

    CONSTANTS:

      lc_bukrs TYPE bukrs
        VALUE '1000',

      lc_docno TYPE zei_j_1ig_docno
        VALUE '5100000040',

      lc_year  TYPE gjahr
        VALUE '2026',

      lc_type  TYPE zei_invrefnum-doc_type
        VALUE 'RE'.

    DATA:
      lv_body       TYPE string,
      lv_http       TYPE i,
      lv_status     TYPE zteinv_rcm_req-req_status,
      lv_log_status TYPE string,
      lv_irn_count  TYPE i,
      ls_final      TYPE zi_einv_rcm_req.

    prepare_mapping( ).

    verify_isolation( ).

    DO 3 TIMES.

      DATA(lv_case) = sy-index.

      "================================================
      " Initialize independent RAP transaction
      "================================================

      CLEAR zcl_einv_rcm_result_tx=>go_test_sink.

      ROLLBACK ENTITIES.

      mo_cds->clear_doubles( ).

      mo_sql->clear_doubles( ).

      zcl_einv_rcm_result_tx=>clear_completions( ).

      CLEAR:
        mv_save_calls,
        ms_result,
        lv_body,
        ls_final.

      "================================================
      " Prepare mock response
      "================================================

      CASE lv_case.

        WHEN 1.

          lv_http       = 200.
          lv_status     = 'SIM_SUCCESS'.
          lv_log_status = 'MOCK_SUCCESS'.
          lv_irn_count  = 1.

          lv_body =
            `{"document_status":"SUCCESS",` &&
            `"govt_response":{"Success":"Y","Data":{` &&
            `"Irn":"` && gc_irn && `",` &&
            `"AckNo":123456789012345,` &&
            `"AckDt":"2026-12-01 15:30:00",` &&
            `"Status":"ACT",` &&
            `"SignedInvoice":"MOCK_SIGNED_INVOICE",` &&
            `"SignedQRCode":"MOCK_SIGNED_QR_CODE"}}}`.

        WHEN 2.

          lv_http       = 200.
          lv_status     = 'SIM_REJECTED'.
          lv_log_status = 'MOCK_REJECTED'.
          lv_irn_count  = 0.

          lv_body =
            `{"document_status":"FAILED",` &&
            `"govt_response":{"Success":"N"},` &&
            `"error_response":{"code":"VALIDATION_ERROR",` &&
            `"message":"Mock GST validation rejection"}}`.

        WHEN 3.

          lv_http       = 0.
          lv_status     = 'SIM_UNKNOWN'.
          lv_log_status = 'MOCK_UNKNOWN'.
          lv_irn_count  = 0.

          CLEAR lv_body.

      ENDCASE.

      "================================================
      " Create request and dependent JSON
      "================================================

      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest

        CREATE FIELDS (
          companycode
          accountingdocument
          fiscalyear
          documenttype
          businessplace
          recipientgstin
          selfinvoicenumber
          selfinvoicedate
          processingmode
          requeststatus
          attemptcount
          createdby
          creationdate
          creationtime
          changeddate
          changedtime
        )

        WITH VALUE #(
          (
            %cid               = 'RCM_COMPLETE'
            companycode        = lc_bukrs
            accountingdocument = lc_docno
            fiscalyear         = lc_year
            documenttype       = lc_type
            businessplace      = '1027'
            recipientgstin     = '27AACCM1261A1Z3'
            selfinvoicenumber  = '5100000040100026'
            selfinvoicedate    = '20260504'
            processingmode     = 'T'
            requeststatus      = 'SIMULATED'
            attemptcount       = 0
            createdby          = 'MOCK_TEST'
            creationdate       = '20260504'
            creationtime       = '120000'
            changeddate        = '20260504'
            changedtime        = '120000'
          )
        )

        CREATE BY \_payload FIELDS (
          creationdate
          creationtime
          jsonpayload
        )

        WITH VALUE #(
          (
            %cid_ref = 'RCM_COMPLETE'

            %target = VALUE #(
              (
                %cid         = 'RCM_COMPLETE_JSON'
                creationdate = '20260504'
                creationtime = '120000'
                jsonpayload  = gc_json
              )
            )
          )
        )

        MAPPED DATA(ls_mapped)
        FAILED DATA(ls_create_failed).

      cl_abap_unit_assert=>assert_initial(
        act = ls_create_failed
        msg = 'Request creation failed.'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lines( ls_mapped-rcmrequest )
        exp = 1
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lines( ls_mapped-requestpayload )
        exp = 1
      ).

      "================================================
      " Success case: update an existing request
      "================================================

      IF lv_case = 1.

        COMMIT ENTITIES
          RESPONSE OF zi_einv_rcm_req
          FAILED DATA(ls_stage_failed).

        DATA(lv_stage_rc) = sy-subrc.

        cl_abap_unit_assert=>assert_equals(
          act = lv_stage_rc
          exp = 0
        ).

        cl_abap_unit_assert=>assert_initial(
          act = ls_stage_failed
        ).

        cl_abap_unit_assert=>assert_equals(
          act = mv_save_calls
          exp = 0
        ).

      ENDIF.

      "Install adapter only in isolated unit test

      zcl_einv_rcm_result_tx=>go_test_sink = me.

      "================================================
      " Execute simulation action
      "================================================

      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest

        EXECUTE runsimulation

        FROM VALUE #(
          (
            companycode        = lc_bukrs
            accountingdocument = lc_docno
            fiscalyear         = lc_year
            documenttype       = lc_type
            %param-httpcode     = lv_http
            %param-responsebody = lv_body
          )
        )

        FAILED DATA(ls_action_failed).

      cl_abap_unit_assert=>assert_initial(
        act = ls_action_failed
        msg = 'RunSimulation action failed.'
      ).

      "================================================
      " Verify updated request buffer
      "================================================

      READ ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        ALL FIELDS

        WITH VALUE #(
          (
            companycode        = lc_bukrs
            accountingdocument = lc_docno
            fiscalyear         = lc_year
            documenttype       = lc_type
          )
        )

        RESULT DATA(lt_final)
        FAILED DATA(ls_read_failed).

      cl_abap_unit_assert=>assert_initial(
        act = ls_read_failed
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lines( lt_final )
        exp = 1
      ).

      ls_final =
        CORRESPONDING #( lt_final[ 1 ] ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_final-requeststatus
        exp = lv_status
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_final-attemptcount
        exp = 1
      ).

      "Verify prepared result matches final request

      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_completion_allowed(
            is_request = ls_final
            iv_json    = gc_json
          )
        exp = abap_true
        msg = 'Prepared completion not registered.'
      ).

      "Reject modified JSON payload

      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_completion_allowed(
            is_request = ls_final
            iv_json    = '{"changed":true}'
          )
        exp = abap_false
      ).

      "================================================
      " Save request and prepared result
      "
      " All database writes use test doubles
      "================================================

      COMMIT ENTITIES
        RESPONSE OF zi_einv_rcm_req
        FAILED DATA(ls_save_failed).

      DATA(lv_save_rc) = sy-subrc.

      CLEAR zcl_einv_rcm_result_tx=>go_test_sink.

      cl_abap_unit_assert=>assert_equals(
        act = lv_save_rc
        exp = 0
        msg = |Save failed for { lv_status }.|
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_save_failed
      ).

      cl_abap_unit_assert=>assert_equals(
        act = mv_save_calls
        exp = 1
        msg = 'Additional save invocation mismatch.'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ms_result-success
        exp = abap_true
      ).

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gt_completions
        msg = 'Prepared completion buffer not cleared.'
      ).

      "================================================
      " Verify saved request
      "================================================

      SELECT SINGLE *
        FROM zteinv_rcm_req
        WHERE bukrs    = @lc_bukrs
          AND docno    = @lc_docno
          AND doc_year = @lc_year
          AND doc_type = @lc_type
        INTO @DATA(ls_saved).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved-req_status
        exp = lv_status
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved-attempt_count
        exp = 1
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved-proc_mode
        exp = 'T'
      ).

      "================================================
      " Verify saved JSON
      "================================================

      SELECT SINGLE einv_json
        FROM ztsd_einv_json
        WHERE bukrs    = @lc_bukrs
          AND docno    = @lc_docno
          AND doc_year = @lc_year
          AND doc_type = @lc_type
        INTO @DATA(lv_saved_json).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lv_saved_json
        exp = gc_json
      ).

      "================================================
      " Verify processing log
      "================================================

      SELECT SINGLE status
        FROM ztsd_ei_log
        WHERE bukrs    = @lc_bukrs
          AND docno    = @lc_docno
          AND doc_year = @lc_year
          AND doc_type = @lc_type
        INTO @DATA(lv_saved_log).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lv_saved_log
        exp = lv_log_status
      ).

      SELECT COUNT( * )
        FROM ztsd_ei_log
        WHERE bukrs    = @lc_bukrs
          AND docno    = @lc_docno
          AND doc_year = @lc_year
          AND doc_type = @lc_type
        INTO @DATA(lv_saved_logs).

      cl_abap_unit_assert=>assert_equals(
        act = lv_saved_logs
        exp = 1
      ).

      "================================================
      " Verify expected IRN count
      "================================================

      SELECT COUNT( * )
        FROM zei_invrefnum
        WHERE bukrs    = @lc_bukrs
          AND docno    = @lc_docno
          AND doc_year = @lc_year
          AND doc_type = @lc_type
        INTO @DATA(lv_saved_irns).

      cl_abap_unit_assert=>assert_equals(
        act = lv_saved_irns
        exp = lv_irn_count
      ).

    ENDDO.

  ENDMETHOD.


  METHOD test_prod_actions_blocked.

    "==================================================
    " STEP 01 - Verify productive safety switch
    "==================================================
    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false.

      cl_abap_unit_assert=>fail(
        msg = 'Productive safety switch must be disabled.'
      ).

      RETURN.

    ENDIF.

    "==================================================
    " STEP 02 - Verify isolated test environment
    "==================================================
    prepare_mapping( ).

    verify_isolation( ).

    cl_abap_unit_assert=>assert_bound(
      act = mo_cds
    ).

    cl_abap_unit_assert=>assert_bound(
      act = mo_sql
    ).

    "Do not install the simulation save adapter
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>go_test_sink
    ).

    "==================================================
    " STEP 03 - Prepare synthetic productive request
    "==================================================
    DATA:
      lt_request TYPE STANDARD TABLE OF
        zteinv_rcm_req WITH EMPTY KEY,

      lt_json    TYPE STANDARD TABLE OF
        ztsd_einv_json WITH EMPTY KEY.

    lt_request = VALUE #(
      (
        client        = sy-mandt
        bukrs         = gc_bukrs
        docno         = gc_docno
        doc_year      = gc_year
        doc_type      = gc_type
        bupla         = 'TEST'
        gstin         = '27AACCM1261A1Z3'
        odn           = gc_odn
        odn_date      = '20990101'
        proc_mode     = 'P'
        req_status    = 'QUEUED'
        attempt_count = 0
        created_by    = 'MOCK_TEST'
        created_on    = '20990101'
        created_at    = '120000'
        changed_on    = '20990101'
        changed_at    = '120000'
      )
    ).

    lt_json = VALUE #(
      (
        client    = sy-mandt
        bukrs     = gc_bukrs
        docno     = gc_docno
        doc_year  = gc_year
        doc_type  = gc_type
        einv_json = gc_json
      )
    ).

    "Insert exclusively into CDS test doubles
    mo_cds->insert_test_data( lt_request ).

    mo_cds->insert_test_data( lt_json ).

    assert_counts(
      iv_request = 1
      iv_json    = 1
      iv_irn     = 0
      iv_log     = 0
    ).

    "==================================================
    " STEP 04 - Attempt unauthorized processing claim
    "==================================================
    MODIFY ENTITIES OF zi_einv_rcm_req

      ENTITY rcmrequest

      EXECUTE claimforsubmission

      FROM VALUE #(
        (
          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type
        )
      )

      FAILED DATA(ls_claim_failed)

      REPORTED DATA(ls_claim_reported).

    cl_abap_unit_assert=>assert_equals(
      act = lines( ls_claim_failed-rcmrequest )
      exp = 1
      msg = 'Unauthorized productive claim was not blocked.'
    ).

    "The isolated transition gate can pass without granting claim ownership.
    DATA(ls_worker_key) = VALUE zi_einv_rcm_req(
      companycode        = gc_bukrs
      accountingdocument = gc_docno
      fiscalyear         = gc_year
      documenttype       = gc_type
      processingmode     = 'P'
    ).
    zcl_einv_rcm_result_tx=>gs_worker_key = ls_worker_key.
    zcl_einv_rcm_result_tx=>gv_worker_running = abap_true.
    zcl_einv_rcm_result_tx=>gv_rap_test_active = abap_true.
    zcl_einv_rcm_result_tx=>gv_claim_pending = abap_false.

    cl_abap_unit_assert=>assert_equals(
      exp = abap_true
      act = zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
              is_request = ls_worker_key
            )
    ).

    MODIFY ENTITIES OF zi_einv_rcm_req
      ENTITY rcmrequest
      EXECUTE claimforsubmission
      FROM VALUE #(
        (
          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type
        )
      )
      FAILED DATA(ls_owner_failed)
      REPORTED DATA(ls_owner_reported).

    zcl_einv_rcm_result_tx=>clear_worker_context( ).

    cl_abap_unit_assert=>assert_equals(
      exp = 1
      act = lines( ls_owner_failed-rcmrequest )
    ).

    DATA lv_owner_rejected TYPE abap_bool.

    LOOP AT ls_owner_reported-rcmrequest INTO DATA(ls_owner_message).
      IF ls_owner_message-%msg IS BOUND
         AND ls_owner_message-%msg->if_message~get_text( ) =
             'Processing claim requires authorized worker.'.
        lv_owner_rejected = abap_true.
        EXIT.
      ENDIF.
    ENDLOOP.

    cl_abap_unit_assert=>assert_equals(
      exp = abap_true
      act = lv_owner_rejected
      msg = 'Direct EML must fail the ownership check even when the test transition gate passes.'
    ).

    "==================================================
    " STEP 05 - Verify request state remains QUEUED
    "==================================================
    READ ENTITIES OF zi_einv_rcm_req

      ENTITY rcmrequest

      ALL FIELDS

      WITH VALUE #(
        (
          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type
        )
      )

      RESULT DATA(lt_queued)

      FAILED DATA(ls_queued_failed).

    cl_abap_unit_assert=>assert_initial(
      act = ls_queued_failed
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lines( lt_queued )
      exp = 1
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lt_queued[ 1 ]-requeststatus
      exp = 'QUEUED'
      msg = 'Blocked claim changed the request status.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lt_queued[ 1 ]-attemptcount
      exp = 0
    ).

    assert_counts(
      iv_request = 1
      iv_json    = 1
      iv_irn     = 0
      iv_log     = 0
    ).

    ROLLBACK ENTITIES.

    "==================================================
    " STEP 06 - Prepare isolated PROCESSING fixture
    "==================================================
    mo_cds->clear_doubles( ).

    mo_sql->clear_doubles( ).

    lt_request[ 1 ]-req_status = 'PROCESSING'.

    lt_request[ 1 ]-attempt_count = 1.

    mo_cds->insert_test_data( lt_request ).

    mo_cds->insert_test_data( lt_json ).

    assert_counts(
      iv_request = 1
      iv_json    = 1
      iv_irn     = 0
      iv_log     = 0
    ).

    "==================================================
    " STEP 07 - Attempt unauthorized completion
    "==================================================
    MODIFY ENTITIES OF zi_einv_rcm_req

      ENTITY rcmrequest

      EXECUTE completesubmission

      FROM VALUE #(
        (
          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type
        )
      )

      FAILED DATA(ls_complete_failed)

      REPORTED DATA(ls_complete_reported).

    cl_abap_unit_assert=>assert_equals(
      act = lines( ls_complete_failed-rcmrequest )
      exp = 1
      msg = 'Unauthorized completion was not blocked.'
    ).

    "==================================================
    " STEP 08 - Verify request remains PROCESSING
    "==================================================
    READ ENTITIES OF zi_einv_rcm_req

      ENTITY rcmrequest

      ALL FIELDS

      WITH VALUE #(
        (
          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type
        )
      )

      RESULT DATA(lt_processing)

      FAILED DATA(ls_processing_failed).

    cl_abap_unit_assert=>assert_initial(
      act = ls_processing_failed
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lines( lt_processing )
      exp = 1
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lt_processing[ 1 ]-requeststatus
      exp = 'PROCESSING'
      msg = 'Blocked completion changed the request status.'
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lt_processing[ 1 ]-attemptcount
      exp = 1
    ).

    "==================================================
    " STEP 09 - Verify original JSON remains unchanged
    "==================================================
    SELECT SINGLE einv_json
      FROM ztsd_einv_json
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @DATA(lv_json).

    cl_abap_unit_assert=>assert_equals(
      act = sy-subrc
      exp = 0
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lv_json
      exp = gc_json
      msg = 'Original JSON payload was changed.'
    ).

    "==================================================
    " STEP 10 - Verify no result records were created
    "==================================================
    assert_counts(
      iv_request = 1
      iv_json    = 1
      iv_irn     = 0
      iv_log     = 0
    ).

    ROLLBACK ENTITIES.

    "==================================================
    " No actual API execution
    " No COMMIT ENTITIES
    " No permanent business records
    "
    " Existing TEARDOWN destroys all test environments.
    "==================================================

  ENDMETHOD.


  METHOD prepare_prod_fixture.

    DATA:
      lt_headers   TYPE STANDARD TABLE OF
        zi_billing_inv_rcm WITH EMPTY KEY,

      lt_items     TYPE zcl_einv_rcm=>ty_items,

      lt_taxes     TYPE zcl_einv_rcm=>ty_taxes,

      lt_suppliers TYPE STANDARD TABLE OF
        i_supplier WITH EMPTY KEY,

      lt_request   TYPE STANDARD TABLE OF
        zteinv_rcm_req WITH EMPTY KEY,

      lt_payload   TYPE STANDARD TABLE OF
        ztsd_einv_json WITH EMPTY KEY.

    CONSTANTS:
      lc_supplier TYPE i_supplier-supplier
        VALUE '0000999999',

      lc_gstin    TYPE string
        VALUE '27AAAAA0000A1Z5'.

    "==================================================
    " STEP 01 - Validate requested test scenario
    "==================================================
    cl_abap_unit_assert=>assert_equals(
      act = xsdbool(
        im_supply = 'RCMDOM'
        OR im_supply = 'RCMIMP'
      )
      exp = abap_true
    ).

    DATA(lv_country) = COND string(
      WHEN im_supply = 'RCMIMP'
      THEN 'HK'
      ELSE 'IN'
    ).

    DATA(lv_seller) = COND string(

      WHEN im_supply = 'RCMIMP'

      THEN
        `"Gstin":"URP",` &&
        `"LglNm":"Test Foreign Supplier",` &&
        `"Addr1":"Test Foreign Address",` &&
        `"Loc":"Hong Kong",` &&
`"Stcd":"96","Pin":999999`

      ELSE
        `"Gstin":"URP",` &&
        `"LglNm":"Test Domestic Supplier",` &&
        `"Addr1":"Test Domestic Address",` &&
        `"Loc":"Test City",` &&
        `"Stcd":"23",` &&
        `"Pin":462046`

    ).

    DATA(lv_origin) = COND string(

      WHEN im_supply = 'RCMIMP'
      THEN `,"OrgCntry":"HK"`

      ELSE ``

    ).

    "==================================================
    " STEP 02 - Prepare synthetic request JSON
    "==================================================
    rv_json =
      `{"Version":"1.1",` &&

      `"TranDtls":{"TaxSch":"GST",` &&
      `"SupTyp":"` && im_supply && `",` &&
      `"RegRev":"Y","IgstOnIntra":"N"},` &&

      `"DocDtls":{"Typ":"INV",` &&
      `"No":"` && gc_odn && `",` &&
      `"Dt":"01/01/2099"},` &&

      `"SellerDtls":{` && lv_seller && `},` &&

      `"BuyerDtls":{"Gstin":"` && lc_gstin && `",` &&
      `"LglNm":"Test Buyer",` &&
      `"Addr1":"Test Buyer Address",` &&
      `"Loc":"Test City",` &&
      `"Pin":440016,"Pos":"27","Stcd":"27"},` &&

      `"ItemList":[{"SlNo":"1",` &&
      `"PrdDesc":"Test Freight Charges",` &&
      `"IsServc":"Y","HsnCd":"9967",` &&
      `"Qty":1,"Unit":"NOS",` &&
      `"UnitPrice":100,"TotAmt":100,` &&
      `"AssAmt":100,"GstRt":5,` &&
      `"IgstAmt":5,"CgstAmt":0,"SgstAmt":0,` &&
      `"TotItemVal":105` &&
      lv_origin && `}],` &&

      `"ValDtls":{"AssVal":100,` &&
      `"CgstVal":0,"SgstVal":0,` &&
      `"IgstVal":5,"TotInvVal":105}}`.

    "==================================================
    " STEP 03 - Prepare original document header
    "==================================================
    lt_headers = VALUE #(
  (
    companycode          = gc_bukrs
    billingdocument      = gc_docno
    fiscalyear           = gc_year
    billingdocumenttype  = gc_type
    einvoicedocumenttype = 'INV'
    companycodecurrency  = 'INR'

    postingdate          = '20990101'

    supplier             = lc_supplier
    suppliercount        = 1
    supplieramount       = -100
    isunregistered       = abap_true

    businessplace        = 'TEST'
    businessplacecount   = 1

    irnrecordcount       = 0
    irnstatus1           = 'Pending'

    rcmcgstamount        = 0
    rcmsgstamount        = 0
    rcmigstamount        = -5
  )
).

    "==================================================
    " STEP 04 - Prepare original accounting items
    "==================================================
    lt_items = VALUE #(
      (
        companycode            = gc_bukrs
        accountingdocument     = gc_docno
        fiscalyear             = gc_year
        accountingdocumentitem = '001'

        taxitemgroup           = '001'
        taxcode                = 'P7'

        transactioncurrency    = 'INR'
        companycodecurrency    = 'INR'
      )
    ).

    "==================================================
    " STEP 05 - Prepare RCM tax group
    "==================================================
    lt_taxes = VALUE #(
   (
     companycode         = gc_bukrs
     accountingdocument  = gc_docno
     fiscalyear          = gc_year

     taxitemgroup        = '001'
     taxcode             = 'P7'

     transactioncurrency = 'INR'
     companycodecurrency = 'INR'
   )
 ).

    "==================================================
    " STEP 06 - Prepare supplier country
    "==================================================
    lt_suppliers = VALUE #(
      (
        supplier = lc_supplier
        country  = lv_country
      )
    ).

    "==================================================
    " STEP 07 - Insert source data into SQL doubles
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

    mo_sql->insert_test_data(
      i_data   = lt_suppliers
      i_client = sy-mandt
    ).

    "==================================================
    " STEP 08 - Prepare queued productive request
    "==================================================
    lt_request = VALUE #(
      (
        client        = sy-mandt
        bukrs         = gc_bukrs
        docno         = gc_docno
        doc_year      = gc_year
        doc_type      = gc_type

        bupla         = 'TEST'
        gstin         = lc_gstin
        odn           = gc_odn
        odn_date      = '20990101'

        proc_mode     = 'P'
        req_status    = 'QUEUED'
        attempt_count = 0

        created_by    = 'UNIT_TEST'
        created_on    = '20990101'
        created_at    = '120000'
        changed_on    = '20990101'
        changed_at    = '120000'
      )
    ).

    lt_payload = VALUE #(
      (
        client    = sy-mandt
        bukrs     = gc_bukrs
        docno     = gc_docno
        doc_year  = gc_year
        doc_type  = gc_type

        erdat     = '20990101'
        uzeit     = '120000'

        einv_json = rv_json
      )
    ).

    "==================================================
    " STEP 09 - Insert into isolated CDS doubles
    "==================================================
    mo_cds->insert_test_data( lt_request ).

    mo_cds->insert_test_data( lt_payload ).

    assert_counts(
      iv_request = 1
      iv_json    = 1
      iv_irn     = 0
      iv_log     = 0
    ).


    "==================================================
    " STEP 10 - Verify original source extraction
    "
    " Must pass before test execution is enabled.
    "==================================================
    DATA:
      ls_header  TYPE zcl_einv_rcm=>ty_header,
      lv_status  TYPE c LENGTH 1,
      lv_message TYPE string.

    DATA(lo_rcm) = NEW zcl_einv_rcm( ).

    lo_rcm->get_document_data(
      EXPORTING
        im_bukrs   = gc_bukrs
        im_docno   = gc_docno
        im_year    = gc_year
      IMPORTING
        es_header  = ls_header
        ev_status  = lv_status
        ev_message = lv_message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = lv_status
      exp = zcl_einv_rcm=>gc_success
      msg = lv_message
    ).

    cl_abap_unit_assert=>assert_equals(
      act = ls_header-supplier
      exp = lc_supplier
    ).

  ENDMETHOD.



  METHOD test_prod_rap_success.

    "==================================================
    " STEP 01 - Verify productive switch remains OFF
    "==================================================
    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false.

      cl_abap_unit_assert=>fail(
        msg = 'Productive safety switch must remain disabled.'
      ).

      RETURN.

    ENDIF.

    "Verify the existing database isolation framework
    prepare_mapping( ).
    verify_isolation( ).

    "==================================================
    " Execute RCMDOM and RCMIMP independently
    "==================================================
    DO 2 TIMES.

      DATA(lv_supply) = COND string(
        WHEN sy-index = 1
        THEN 'RCMDOM'
        ELSE 'RCMIMP'
      ).

      ROLLBACK ENTITIES.

      zcl_einv_rcm_result_tx=>clear_worker_context( ).

      mo_cds->clear_doubles( ).
      mo_sql->clear_doubles( ).

      "------------------------------------------------
      " STEP 02 - Prepare isolated source and queue
      "------------------------------------------------
      DATA(lv_json) = prepare_prod_fixture(
        im_supply = lv_supply
      ).

      DATA(ls_key) = VALUE zi_einv_rcm_req(
        companycode        = gc_bukrs
        accountingdocument = gc_docno
        fiscalyear         = gc_year
        documenttype       = gc_type
        processingmode     = 'P'
      ).

      "Verify ordinary execution remains blocked
      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
            is_request = ls_key
          )
        exp = abap_false
      ).

      "------------------------------------------------
      " STEP 03 - Install private test context
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>gs_worker_key =
        ls_key.

      zcl_einv_rcm_result_tx=>gv_worker_running =
        abap_true.

      zcl_einv_rcm_result_tx=>gv_rap_test_active =
        abap_true.

      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
            is_request = ls_key
          )
        exp = abap_true
        msg = |{ lv_supply }: Test context not authorized.|
      ).

      "Reject any other document identity
      DATA(ls_other_key) = ls_key.

      ls_other_key-accountingdocument = '9999999998'.

      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
            is_request = ls_other_key
          )
        exp = abap_false
      ).

      "------------------------------------------------
      " STEP 04 - Execute actual RAP claim action
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>gv_claim_pending =
        abap_true.

      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE claimforsubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_claim_failed)
        REPORTED DATA(ls_claim_reported).

      zcl_einv_rcm_result_tx=>gv_claim_pending =
        abap_false.

      cl_abap_unit_assert=>assert_initial(
        act = ls_claim_failed
        msg = |{ lv_supply }: RAP claim failed.|
      ).

      "------------------------------------------------
      " STEP 05 - Commit isolated processing claim
      "------------------------------------------------
      COMMIT ENTITIES
        RESPONSE OF zi_einv_rcm_req
        FAILED DATA(ls_claim_save_failed)
        REPORTED DATA(ls_claim_save_reported).

      DATA(lv_claim_rc) = sy-subrc.

      cl_abap_unit_assert=>assert_equals(
        act = lv_claim_rc
        exp = 0
        msg = |{ lv_supply }: Claim save failed.|
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_claim_save_failed
      ).

      "------------------------------------------------
      " STEP 06 - Read committed PROCESSING state
      "------------------------------------------------
      SELECT SINGLE *
        FROM zi_einv_rcm_req
        WHERE companycode        = @gc_bukrs
          AND accountingdocument = @gc_docno
          AND fiscalyear         = @gc_year
          AND documenttype       = @gc_type
        INTO @DATA(ls_processing).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-requeststatus
        exp = 'PROCESSING'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-attemptcount
        exp = 1
      ).

      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 0
        iv_log     = 0
      ).

      "------------------------------------------------
      " STEP 07 - Reject duplicate processing claim
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>gv_claim_pending =
        abap_true.

      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE claimforsubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_duplicate_failed).

      zcl_einv_rcm_result_tx=>gv_claim_pending =
        abap_false.

      cl_abap_unit_assert=>assert_equals(
        act = lines( ls_duplicate_failed-rcmrequest )
        exp = 1
        msg = 'Duplicate processing claim was not blocked.'
      ).

      ROLLBACK ENTITIES.

      "------------------------------------------------
      " STEP 08 - Prepare synthetic provider response
      "
      " No actual HTTP execution.
      "------------------------------------------------
      DATA(lv_response) =
        `{"document_status":"SUCCESS",` &&
        `"govt_response":{"Success":"Y","Data":{` &&
        `"Irn":"` && gc_irn && `",` &&
        `"AckNo":123456789012345,` &&
        `"AckDt":"2099-01-01 12:00:00",` &&
        `"Status":"ACT",` &&
        `"SignedInvoice":"UNIT_TEST_SIGNED_INVOICE",` &&
        `"SignedQRCode":"UNIT_TEST_SIGNED_QR_CODE"` &&
        `}}}`.

      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>map_provider_response(
          is_request = ls_processing
          is_http = VALUE #(
            status         = 'R'
            post_attempted = abap_true
            http_code      = 200
            response_body  = lv_response
          )
        ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-valid
        exp = abap_true
        msg = ls_mapping-message
      ).

      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>get_prod_mapping_status(
            is_request = ls_processing
            is_mapping = ls_mapping
          )
        exp = 'SUCCESS'
      ).

      "------------------------------------------------
      " STEP 09 - Prepare private completion context
      "------------------------------------------------
      DATA(ls_final) = ls_processing.

      ls_final-requeststatus = 'SUCCESS'.

      ls_final-changeddate =
        cl_abap_context_info=>get_system_date( ).

      ls_final-changedtime =
        cl_abap_context_info=>get_system_time( ).

      ls_mapping-log_row-erdat =
        ls_final-changeddate.

      ls_mapping-log_row-uzeit =
        ls_final-changedtime.

      zcl_einv_rcm_result_tx=>gs_worker_before =
        ls_processing.

      zcl_einv_rcm_result_tx=>gs_worker_final =
        ls_final.

      zcl_einv_rcm_result_tx=>gv_worker_json =
        lv_json.

      zcl_einv_rcm_result_tx=>gs_worker_mapping =
        ls_mapping.

      zcl_einv_rcm_result_tx=>gv_result_ready =
        abap_true.

      zcl_einv_rcm_result_tx=>gv_result_written =
        abap_false.

      "------------------------------------------------
      " STEP 10 - Verify completion safeguards
      "------------------------------------------------
      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
            is_request = ls_final
            iv_json    = lv_json
          )
        exp = abap_true
        msg = |{ lv_supply }: Completion not authorized.|
      ).

      "Reject modified JSON payload
      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
            is_request = ls_final
            iv_json    = '{"changed":true}'
          )
        exp = abap_false
        msg = 'Modified JSON payload was accepted.'
      ).

      "------------------------------------------------
      " STEP 11 - Execute actual RAP completion action
      "------------------------------------------------
      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE completesubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_complete_failed)
        REPORTED DATA(ls_complete_reported).

      cl_abap_unit_assert=>assert_initial(
        act = ls_complete_failed
        msg = |{ lv_supply }: Completion action failed.|
      ).

      "Additional persistence must not run yet
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>gv_result_written
        exp = abap_false
      ).

      "------------------------------------------------
      " STEP 12 - Execute actual RAP save sequence
      "
      " All database writes use test doubles.
      "------------------------------------------------
      COMMIT ENTITIES
        RESPONSE OF zi_einv_rcm_req
        FAILED DATA(ls_result_failed)
        REPORTED DATA(ls_result_reported).

      DATA(lv_result_rc) = sy-subrc.

      cl_abap_unit_assert=>assert_equals(
        act = lv_result_rc
        exp = 0
        msg = |{ lv_supply }: Productive result save failed.|
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_result_failed
      ).

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>gv_result_written
        exp = abap_true
        msg = 'Additional saver was not executed.'
      ).

      "------------------------------------------------
      " STEP 13 - Verify atomic result persistence
      "------------------------------------------------
      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 1
        iv_log     = 1
      ).

      SELECT SINGLE *
        FROM zteinv_rcm_req
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_saved_request).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_request-req_status
        exp = 'SUCCESS'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_request-attempt_count
        exp = 1
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_request-proc_mode
        exp = 'P'
      ).

      "------------------------------------------------
      " STEP 14 - Verify persisted IRN
      "------------------------------------------------
      SELECT SINGLE *
        FROM zei_invrefnum
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_saved_irn).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = CONV string( ls_saved_irn-irn )
        exp = gc_irn
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_irn-irn_status
        exp = 'ACT'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = CONV string( ls_saved_irn-odn )
        exp = gc_odn
      ).

      cl_abap_unit_assert=>assert_equals(
        act = CONV string( ls_saved_irn-ack_no )
        exp = '123456789012345'
      ).

      "------------------------------------------------
      " STEP 15 - Verify processing log
      "------------------------------------------------
      SELECT SINGLE *
        FROM ztsd_ei_log
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_saved_log).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_log-method
        exp = 'GENERATE_IRN'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_log-status
        exp = 'IRN Generated Successfully'
      ).

      "------------------------------------------------
      " STEP 16 - Verify original JSON unchanged
      "------------------------------------------------
      SELECT SINGLE einv_json
        FROM ztsd_einv_json
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(lv_saved_json).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lv_saved_json
        exp = lv_json
      ).

      "------------------------------------------------
      " STEP 17 - Clear private execution context
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>clear_worker_context( ).

      cl_abap_unit_assert=>assert_equals(
        act =
          zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
            is_request = ls_key
          )
        exp = abap_false
      ).

      mo_cds->clear_doubles( ).
      mo_sql->clear_doubles( ).

      assert_counts(
        iv_request = 0
        iv_json    = 0
        iv_irn     = 0
        iv_log     = 0
      ).

    ENDDO.

    "No actual HTTP POST.
    "No permanent dummy records.
    "Both productive switches remain disabled.

  ENDMETHOD.

  METHOD test_prod_rap_rollback.

    "==================================================
    " STEP 01 - Require disabled productive staging
    "
    " The existing private RAP guard also checks that
    " GC_LIVE_IRN_ENABLED is ABAP_FALSE.
    "==================================================
    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false.
      cl_abap_unit_assert=>fail(
        msg = 'Productive staging must remain disabled.'
      ).
      RETURN.
    ENDIF.

    cl_abap_unit_assert=>assert_bound( act = mo_cds ).
    cl_abap_unit_assert=>assert_bound( act = mo_sql ).
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>go_test_sink
    ).

    "Verify all four persistence dependencies are isolated.
    prepare_mapping( ).
    verify_isolation( ).

    "The same actual RAP save path is tested for both
    "domestic RCM and import of services.
    DO 2 TIMES.

      DATA(lv_supply) = COND string(
        WHEN sy-index = 1 THEN 'RCMDOM'
        ELSE 'RCMIMP'
      ).

      ROLLBACK ENTITIES.
      zcl_einv_rcm_result_tx=>clear_worker_context( ).
      mo_cds->clear_doubles( ).
      mo_sql->clear_doubles( ).

      "------------------------------------------------
      " STEP 02 - Prepare a synthetic QUEUED request
      "------------------------------------------------
      DATA(lv_json) = prepare_prod_fixture(
        im_supply = lv_supply
      ).

      DATA(ls_key) = VALUE zi_einv_rcm_req(
        companycode        = gc_bukrs
        accountingdocument = gc_docno
        fiscalyear         = gc_year
        documenttype       = gc_type
        processingmode     = 'P'
      ).

      "Normal productive execution must remain blocked.
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
                is_request = ls_key )
        exp = abap_false
      ).

      "Private test context, limited to the synthetic key.
      zcl_einv_rcm_result_tx=>gs_worker_key      = ls_key.
      zcl_einv_rcm_result_tx=>gv_worker_running  = abap_true.
      zcl_einv_rcm_result_tx=>gv_rap_test_active = abap_true.

      "This check also requires both productive switches OFF.
      IF zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
           is_request = ls_key ) <> abap_true.
        cl_abap_unit_assert=>fail(
          msg = |{ lv_supply }: Isolated RAP context not authorized.|
        ).
        RETURN.
      ENDIF.

      "------------------------------------------------
      " STEP 03 - Claim and commit PROCESSING state
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>gv_claim_pending = abap_true.

      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE claimforsubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_claim_failed)
        REPORTED DATA(ls_claim_reported).

      zcl_einv_rcm_result_tx=>gv_claim_pending = abap_false.

      cl_abap_unit_assert=>assert_initial(
        act = ls_claim_failed
        msg = |{ lv_supply }: Claim action failed.|
      ).

      COMMIT ENTITIES
        RESPONSE OF zi_einv_rcm_req
        FAILED DATA(ls_claim_save_failed)
        REPORTED DATA(ls_claim_save_reported).

      DATA(lv_claim_rc) = sy-subrc.

      cl_abap_unit_assert=>assert_equals(
        act = lv_claim_rc
        exp = 0
        msg = |{ lv_supply }: Claim save failed.|
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_claim_save_failed
      ).

      SELECT SINGLE *
        FROM zi_einv_rcm_req
        WHERE companycode        = @gc_bukrs
          AND accountingdocument = @gc_docno
          AND fiscalyear         = @gc_year
          AND documenttype       = @gc_type
        INTO @DATA(ls_processing).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-requeststatus
        exp = 'PROCESSING'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-attemptcount
        exp = 1
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-processingmode
        exp = 'P'
      ).

      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 0
        iv_log     = 0
      ).

      "------------------------------------------------
      " STEP 04 - Map synthetic provider SUCCESS
      "
      " No real HTTP request is performed.
      "------------------------------------------------
      DATA(lv_response) =
        `{"document_status":"SUCCESS",` &&
        `"govt_response":{"Success":"Y","Data":{` &&
        `"Irn":"` && gc_irn && `",` &&
        `"AckNo":123456789012345,` &&
        `"AckDt":"2099-01-01 12:00:00",` &&
        `"Status":"ACT",` &&
        `"SignedInvoice":"UNIT_TEST_SIGNED_INVOICE",` &&
        `"SignedQRCode":"UNIT_TEST_SIGNED_QR_CODE"` &&
        `}}}`.

      DATA(ls_mapping) =
        zcl_einv_rcm_result_map=>map_provider_response(
          is_request = ls_processing
          is_http    = VALUE #(
            status         = 'R'
            post_attempted = abap_true
            http_code      = 200
            response_body  = lv_response
          )
        ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-valid
        exp = abap_true
        msg = ls_mapping-message
      ).

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ls_processing
                is_mapping = ls_mapping )
        exp = 'SUCCESS'
      ).

      "------------------------------------------------
      " STEP 05 - Prepare normal completion context
      "------------------------------------------------
      DATA(ls_final) = ls_processing.

      ls_final-requeststatus = 'SUCCESS'.
      ls_final-changeddate = cl_abap_context_info=>get_system_date( ).
      ls_final-changedtime = cl_abap_context_info=>get_system_time( ).

      ls_mapping-log_row-erdat = ls_final-changeddate.
      ls_mapping-log_row-uzeit = ls_final-changedtime.

      zcl_einv_rcm_result_tx=>gs_worker_before  = ls_processing.
      zcl_einv_rcm_result_tx=>gs_worker_final   = ls_final.
      zcl_einv_rcm_result_tx=>gv_worker_json    = lv_json.
      zcl_einv_rcm_result_tx=>gs_worker_mapping = ls_mapping.
      zcl_einv_rcm_result_tx=>gv_result_ready   = abap_true.
      zcl_einv_rcm_result_tx=>gv_result_written = abap_false.

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
                is_request = ls_final
                iv_json    = lv_json )
        exp = abap_true
        msg = |{ lv_supply }: Valid completion rejected.|
      ).

      "------------------------------------------------
      " STEP 06 - Execute actual completion action
      "------------------------------------------------
      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE completesubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_complete_failed)
        REPORTED DATA(ls_complete_reported).

      cl_abap_unit_assert=>assert_initial(
        act = ls_complete_failed
        msg = |{ lv_supply }: Completion action failed.|
      ).

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>gv_result_written
        exp = abap_false
      ).

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fault_hit
      ).

      "------------------------------------------------
      " STEP 07 - Arm one-shot fault AFTER the action
      "
      " Save-time validation is still executed normally.
      " WRITE_ROWS inserts the IRN into its SQL double,
      " then simulates a log-write failure.
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>gv_rap_test_fail_log = abap_true.

      COMMIT ENTITIES
        RESPONSE OF zi_einv_rcm_req
        FAILED DATA(ls_result_failed)
        REPORTED DATA(ls_result_reported).

      "Capture evidence before resetting the transaction.
      DATA(lv_result_rc) = sy-subrc.
      DATA(lv_fault_hit) =
        zcl_einv_rcm_result_tx=>gv_rap_test_fault_hit.
      DATA(lv_result_written) =
        zcl_einv_rcm_result_tx=>gv_result_written.

      "An EML consumer must roll back after a late failure.
      "Do not clear doubles before verifying persisted data.
      ROLLBACK ENTITIES.

      "------------------------------------------------
      " STEP 08 - Verify late failure, not early rejection
      "------------------------------------------------
      cl_abap_unit_assert=>assert_equals(
        act = lv_result_rc
        exp = 8
        msg = |{ lv_supply }: Expected RAP late-save failure.|
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lv_fault_hit
        exp = abap_true
        msg = |{ lv_supply }: Fault after IRN insert not reached.|
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lv_result_written
        exp = abap_false
        msg = 'Failed save must not confirm result persistence.'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = xsdbool(
          line_exists( ls_result_failed-rcmrequest[
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          ] )
        )
        exp = abap_true
        msg = 'Expected failed RAP request key was not returned.'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = xsdbool(
          line_exists( ls_result_reported-rcmrequest[
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          ] )
        )
        exp = abap_true
        msg = 'Expected reported RAP request key was not returned.'
      ).

      "------------------------------------------------
      " STEP 09 - Verify actual rollback in doubles
      "------------------------------------------------
      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 0
        iv_log     = 0
      ).

      SELECT SINGLE *
        FROM zi_einv_rcm_req
        WHERE companycode        = @gc_bukrs
          AND accountingdocument = @gc_docno
          AND fiscalyear         = @gc_year
          AND documenttype       = @gc_type
        INTO @DATA(ls_after_rollback).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      "Compare the entire committed PROCESSING before-image.
      cl_abap_unit_assert=>assert_equals(
        act = ls_after_rollback
        exp = ls_processing
        msg = |{ lv_supply }: Committed claim was modified.|
      ).

      SELECT SINGLE einv_json
        FROM ztsd_einv_json
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(lv_saved_json).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = lv_saved_json
        exp = lv_json
        msg = 'Original JSON changed after failed completion.'
      ).

      "------------------------------------------------
      " STEP 10 - Clear private test context and data
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>clear_worker_context( ).

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fail_log
      ).

      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fault_hit
      ).

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
                is_request = ls_key )
        exp = abap_false
      ).

      "Only now clear the isolated records.
      mo_cds->clear_doubles( ).
      mo_sql->clear_doubles( ).

      assert_counts(
        iv_request = 0
        iv_json    = 0
        iv_irn     = 0
        iv_log     = 0
      ).

    ENDDO.

  ENDMETHOD.

  METHOD test_prod_rap_rejected.

    run_prod_rap_outcome(
      iv_status = CONV #( 'REJECTED' )
    ).

  ENDMETHOD.


  METHOD test_prod_rap_unknown.

    run_prod_rap_outcome(
      iv_status = CONV #( 'UNKNOWN' )
    ).

  ENDMETHOD.


  METHOD test_prod_rap_prep_error.

    run_prod_rap_outcome(
      iv_status = CONV #( 'PREP_ERROR' )
    ).

  ENDMETHOD.

  METHOD run_prod_rap_outcome.

    "==================================================
    " STEP 01 - Require disabled productive staging
    "
    " The existing private RAP guard also checks that
    " GC_LIVE_IRN_ENABLED is ABAP_FALSE.
    "==================================================
    IF zcl_einv_rcm_request=>is_productive_enabled( )
         <> abap_false.
      cl_abap_unit_assert=>fail(
        msg = 'Productive staging must remain disabled.'
      ).
      RETURN.
    ENDIF.

    IF iv_status <> 'REJECTED'
       AND iv_status <> 'UNKNOWN'
       AND iv_status <> 'PREP_ERROR'.
      cl_abap_unit_assert=>fail(
        msg = 'Unsupported terminal status for this test.'
      ).
      RETURN.
    ENDIF.

    cl_abap_unit_assert=>assert_bound( act = mo_cds ).
    cl_abap_unit_assert=>assert_bound( act = mo_sql ).
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>go_test_sink
    ).

    "Verify all four persistence dependencies are isolated.
    prepare_mapping( ).
    verify_isolation( ).

    "Run each terminal outcome for domestic RCM and import of services.
    DO 2 TIMES.

      DATA(lv_supply) = COND string(
        WHEN sy-index = 1 THEN 'RCMDOM'
        ELSE 'RCMIMP'
      ).

      DATA(lv_case) = |{ iv_status } / { lv_supply }|.

      ROLLBACK ENTITIES.
      zcl_einv_rcm_result_tx=>clear_worker_context( ).
      mo_cds->clear_doubles( ).
      mo_sql->clear_doubles( ).

      "------------------------------------------------
      " STEP 02 - Prepare a synthetic QUEUED request
      "------------------------------------------------
      DATA(lv_json) = prepare_prod_fixture(
        im_supply = lv_supply
      ).

      DATA(ls_key) = VALUE zi_einv_rcm_req(
        companycode        = gc_bukrs
        accountingdocument = gc_docno
        fiscalyear         = gc_year
        documenttype       = gc_type
        processingmode     = 'P'
      ).

      "Normal productive execution must remain blocked.
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
                is_request = ls_key )
        exp = abap_false
      ).

      "Private test context, limited to the synthetic key.
      zcl_einv_rcm_result_tx=>gs_worker_key      = ls_key.
      zcl_einv_rcm_result_tx=>gv_worker_running  = abap_true.
      zcl_einv_rcm_result_tx=>gv_rap_test_active = abap_true.

      "This check also requires both productive switches OFF.
      IF zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
           is_request = ls_key ) <> abap_true.
        cl_abap_unit_assert=>fail(
          msg = |{ lv_case }: Isolated RAP context not authorized.|
        ).
        RETURN.
      ENDIF.

      "------------------------------------------------
      " STEP 03 - Claim and commit PROCESSING state
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>gv_claim_pending = abap_true.

      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE claimforsubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_claim_failed)
        REPORTED DATA(ls_claim_reported).

      zcl_einv_rcm_result_tx=>gv_claim_pending = abap_false.

      cl_abap_unit_assert=>assert_initial(
        act = ls_claim_failed
        msg = |{ lv_case }: Claim action failed.|
      ).

      COMMIT ENTITIES
        RESPONSE OF zi_einv_rcm_req
        FAILED DATA(ls_claim_save_failed)
        REPORTED DATA(ls_claim_save_reported).

      DATA(lv_claim_rc) = sy-subrc.

      cl_abap_unit_assert=>assert_equals(
        act = lv_claim_rc
        exp = 0
        msg = |{ lv_case }: Claim save failed.|
      ).

      cl_abap_unit_assert=>assert_initial(
        act = ls_claim_save_failed
      ).

      SELECT SINGLE *
        FROM zi_einv_rcm_req
        WHERE companycode        = @gc_bukrs
          AND accountingdocument = @gc_docno
          AND fiscalyear         = @gc_year
          AND documenttype       = @gc_type
        INTO @DATA(ls_processing).

      cl_abap_unit_assert=>assert_equals(
        act = sy-subrc
        exp = 0
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-requeststatus
        exp = 'PROCESSING'
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-attemptcount
        exp = 1
      ).

      cl_abap_unit_assert=>assert_equals(
        act = ls_processing-processingmode
        exp = 'P'
      ).

      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 0
        iv_log     = 0
      ).

      "------------------------------------------------
      " STEP 04 - Prepare outcome-specific mapping
      " No real HTTP request. No live worker invocation.
      "------------------------------------------------
      DATA:
        ls_mapping         TYPE zcl_einv_rcm_result_map=>ty_mapping,
        lv_expected_log    TYPE string,
        lv_expected_code   TYPE string,
        lv_expected_result TYPE c LENGTH 1.

      CLEAR: ls_mapping, lv_expected_log,
             lv_expected_code, lv_expected_result.

      CASE iv_status.

        WHEN 'REJECTED'.

          "Known rejection fixture from TEST_PROVIDER_ERRORS.
          ls_mapping =
            zcl_einv_rcm_result_map=>map_provider_response(
              is_request = ls_processing
              is_http    = VALUE #(
                status         = 'R'
                post_attempted = abap_true
                http_code      = 200
                response_body  =
                  `{"Status":0,"ErrorDetails":[{` &&
                  `"ErrorCode":"2211",` &&
                  `"ErrorMessage":"Supplier and recipient GSTIN ` &&
                  `should not be the same."}],` &&
                  `"Data":null,"InfoDtls":null}`
              )
            ).

          lv_expected_result = 'E'.
          lv_expected_log    = 'IRN Rejected'.
          lv_expected_code   = '2211'.

        WHEN 'UNKNOWN'.

          "A timeout cannot establish whether an IRN was created.
          "Same synthetic HTTP response as TEST_PROVIDER_ERRORS.
          ls_mapping =
            zcl_einv_rcm_result_map=>map_provider_response(
              is_request = ls_processing
              is_http    = VALUE #(
                status         = 'R'
                post_attempted = abap_true
                http_code      = 504
                response_body  =
                  `<html><body>504 Gateway Time-out</body></html>`
              )
            ).

          lv_expected_result = 'U'.
          lv_expected_log    = 'IRN Outcome Unknown'.
          lv_expected_code   = 'HTTP_504'.

        WHEN 'PREP_ERROR'.

          "Replicate the prepared mapping used by RUN_PRODUCTIVE
          "when no HTTP POST was attempted. This tests the RAP
          "completion path, not the HTTP preparation implementation.
          DATA(lv_prep_message) =
            `Unit test: IRN submission preparation failed.`.

          ls_mapping = VALUE #(
            valid   = abap_true
            outcome = 'E'
            has_log = abap_true
            has_irn = abap_false
            message = lv_prep_message
            log_row = VALUE #(
              bukrs    = gc_bukrs
              docno    = gc_docno
              doc_year = gc_year
              doc_type = gc_type
              method   = 'GENERATE_IRN'
              erdat    = cl_abap_context_info=>get_system_date( )
              uzeit    = cl_abap_context_info=>get_system_time( )
              status   = 'IRN Preparation Failed'
              message  = lv_prep_message
            )
          ).

          lv_expected_result = 'E'.
          lv_expected_log    = 'IRN Preparation Failed'.
          lv_expected_code   = 'IRN submission preparation failed'.

      ENDCASE.

      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-valid
        exp = abap_true
        msg = |{ lv_case }: { ls_mapping-message }|
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-outcome
        exp = lv_expected_result
        msg = |{ lv_case }: Incorrect mapped outcome.|
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_log
        exp = abap_true
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_mapping-has_irn
        exp = abap_false
      ).
      cl_abap_unit_assert=>assert_initial(
        act = ls_mapping-irn_row
      ).
      cl_abap_unit_assert=>assert_equals(
        act = CONV string( ls_mapping-log_row-status )
        exp = lv_expected_log
      ).
      cl_abap_unit_assert=>assert_equals(
        act = xsdbool( ls_mapping-log_row-message CS lv_expected_code )
        exp = abap_true
        msg = |{ lv_case }: Expected diagnostic text missing.|
      ).
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>get_prod_mapping_status(
                is_request = ls_processing
                is_mapping = ls_mapping )
        exp = iv_status
        msg = |{ lv_case }: Incorrect productive terminal state.|
      ).

      "------------------------------------------------
      " STEP 05 - Prepare the private completion context
      "------------------------------------------------
      DATA(ls_final) = ls_processing.
      ls_final-requeststatus = iv_status.
      ls_final-changeddate = cl_abap_context_info=>get_system_date( ).
      ls_final-changedtime = cl_abap_context_info=>get_system_time( ).

      ls_mapping-log_row-erdat = ls_final-changeddate.
      ls_mapping-log_row-uzeit = ls_final-changedtime.

      zcl_einv_rcm_result_tx=>gs_worker_before  = ls_processing.
      zcl_einv_rcm_result_tx=>gs_worker_final   = ls_final.
      zcl_einv_rcm_result_tx=>gv_worker_json    = lv_json.
      zcl_einv_rcm_result_tx=>gs_worker_mapping = ls_mapping.
      zcl_einv_rcm_result_tx=>gv_result_ready   = abap_true.
      zcl_einv_rcm_result_tx=>gv_result_written = abap_false.

      "The existing rollback test's fault injection stays inactive.
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fail_log
      ).
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fault_hit
      ).
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
                is_request = ls_final
                iv_json    = lv_json )
        exp = abap_true
        msg = |{ lv_case }: Valid completion rejected.|
      ).
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
                is_request = ls_final
                iv_json    = '{"changed":true}' )
        exp = abap_false
        msg = |{ lv_case }: Modified JSON accepted.|
      ).

      "------------------------------------------------
      " STEP 06 - Actual RAP completion action
      "------------------------------------------------
      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE completesubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_complete_failed)
        REPORTED DATA(ls_complete_reported).

      cl_abap_unit_assert=>assert_initial(
        act = ls_complete_failed
        msg = |{ lv_case }: Completion action failed.|
      ).
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>gv_result_written
        exp = abap_false
        msg = |{ lv_case }: Result written before save.|
      ).
      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 0
        iv_log     = 0
      ).

      "------------------------------------------------
      " STEP 07 - Commit through actual RAP additional saver
      " A non-success business outcome must still save correctly.
      "------------------------------------------------
      COMMIT ENTITIES
        RESPONSE OF zi_einv_rcm_req
        FAILED DATA(ls_result_failed)
        REPORTED DATA(ls_result_reported).

      DATA(lv_result_rc) = sy-subrc.
      IF lv_result_rc <> 0 OR ls_result_failed IS NOT INITIAL.
        ROLLBACK ENTITIES.
        cl_abap_unit_assert=>fail(
          msg = |{ lv_case }: Result commit failed; RC { lv_result_rc }.|
        ).
        RETURN.
      ENDIF.

      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>gv_result_written
        exp = abap_true
        msg = |{ lv_case }: Additional saver not confirmed.|
      ).
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fault_hit
      ).

      "------------------------------------------------
      " STEP 08 - Verify committed terminal state and log
      "------------------------------------------------
      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 0
        iv_log     = 1
      ).

      SELECT SINGLE *
        FROM zi_einv_rcm_req
        WHERE companycode        = @gc_bukrs
          AND accountingdocument = @gc_docno
          AND fiscalyear         = @gc_year
          AND documenttype       = @gc_type
        INTO @DATA(ls_saved_request).

      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_request
        exp = ls_final
        msg = |{ lv_case }: Committed request differs from target.|
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_request-requeststatus
        exp = iv_status
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_request-attemptcount
        exp = 1
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_request-processingmode
        exp = 'P'
      ).

      SELECT SINGLE *
        FROM ztsd_ei_log
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_saved_log).

      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_log-method
        exp = 'GENERATE_IRN'
      ).
      cl_abap_unit_assert=>assert_equals(
        act = CONV string( ls_saved_log-status )
        exp = lv_expected_log
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_log-message
        exp = ls_mapping-log_row-message
      ).
      cl_abap_unit_assert=>assert_equals(
        act = xsdbool( ls_saved_log-message CS lv_expected_code )
        exp = abap_true
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_log-erdat
        exp = ls_mapping-log_row-erdat
      ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_saved_log-uzeit
        exp = ls_mapping-log_row-uzeit
      ).

      SELECT SINGLE einv_json
        FROM ztsd_einv_json
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(lv_saved_json).

      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals(
        act = lv_saved_json
        exp = lv_json
        msg = |{ lv_case }: Original JSON changed.|
      ).

      "------------------------------------------------
      " STEP 09 - Reject replay of the terminal request
      " Test with the private context still active, so the
      " rejection is not merely caused by the global OFF switch.
      "------------------------------------------------
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
                is_request = ls_key )
        exp = abap_true
      ).
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
                is_request = ls_final
                iv_json    = lv_json )
        exp = abap_false
        msg = |{ lv_case }: Completed result authorized again.|
      ).

      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE completesubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_replay_failed).

      ROLLBACK ENTITIES.

      cl_abap_unit_assert=>assert_equals(
        act = lines( ls_replay_failed-rcmrequest )
        exp = 1
        msg = |{ lv_case }: Repeat completion was not rejected.|
      ).

      "No new processing claim may be made for a terminal request.
      zcl_einv_rcm_result_tx=>gv_claim_pending = abap_true.
      MODIFY ENTITIES OF zi_einv_rcm_req
        ENTITY rcmrequest
        EXECUTE claimforsubmission
        FROM VALUE #(
          (
            companycode        = gc_bukrs
            accountingdocument = gc_docno
            fiscalyear         = gc_year
            documenttype       = gc_type
          )
        )
        FAILED DATA(ls_repeat_claim_failed).
      zcl_einv_rcm_result_tx=>gv_claim_pending = abap_false.

      ROLLBACK ENTITIES.

      cl_abap_unit_assert=>assert_equals(
        act = lines( ls_repeat_claim_failed-rcmrequest )
        exp = 1
        msg = |{ lv_case }: Terminal request claimed again.|
      ).

      "Verify persistence before clearing doubles.
      assert_counts(
        iv_request = 1
        iv_json    = 1
        iv_irn     = 0
        iv_log     = 1
      ).
      SELECT SINGLE *
        FROM zi_einv_rcm_req
        WHERE companycode        = @gc_bukrs
          AND accountingdocument = @gc_docno
          AND fiscalyear         = @gc_year
          AND documenttype       = @gc_type
        INTO @DATA(ls_after_replay).
      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_after_replay
        exp = ls_saved_request
        msg = |{ lv_case }: Terminal request modified by replay.|
      ).

      SELECT SINGLE *
        FROM ztsd_ei_log
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(ls_log_after_replay).
      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals(
        act = ls_log_after_replay
        exp = ls_saved_log
        msg = |{ lv_case }: Processing log modified by replay.|
      ).

      SELECT SINGLE einv_json
        FROM ztsd_einv_json
        WHERE bukrs    = @gc_bukrs
          AND docno    = @gc_docno
          AND doc_year = @gc_year
          AND doc_type = @gc_type
        INTO @DATA(lv_json_after_replay).
      cl_abap_unit_assert=>assert_equals( act = sy-subrc exp = 0 ).
      cl_abap_unit_assert=>assert_equals(
        act = lv_json_after_replay
        exp = lv_json
        msg = |{ lv_case }: JSON modified by replay.|
      ).

      "------------------------------------------------
      " STEP 10 - Clear private context and isolated records
      "------------------------------------------------
      zcl_einv_rcm_result_tx=>clear_worker_context( ).
      cl_abap_unit_assert=>assert_equals(
        act = zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
                is_request = ls_key )
        exp = abap_false
      ).
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fail_log
      ).
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gv_rap_test_fault_hit
      ).

      mo_cds->clear_doubles( ).
      mo_sql->clear_doubles( ).
      assert_counts(
        iv_request = 0
        iv_json    = 0
        iv_irn     = 0
        iv_log     = 0
      ).

    ENDDO.

  ENDMETHOD.


  METHOD seed_cleanup_marker.

    zcl_einv_rcm_result_tx=>gs_rap_claim = VALUE #(
      phase              = zcl_einv_rcm_result_tx=>gc_rap_claim_save
      client             = sy-mandt
      companycode        = gc_bukrs
      accountingdocument = gc_docno
      fiscalyear         = gc_year
      documenttype       = gc_type
      created_by         = cl_abap_context_info=>get_user_technical_name( )
    ).

  ENDMETHOD.


  METHOD test_orphan_payload_blocked.

    DATA lt_requests TYPE STANDARD TABLE OF zteinv_rcm_req WITH EMPTY KEY.

    prepare_mapping( ).
    verify_isolation( ).

    "Seed a committed orphan in the existing CDS test double.
    lt_requests = VALUE #(
      (
        client        = sy-mandt
        bukrs         = gc_bukrs
        docno         = gc_docno
        doc_year      = gc_year
        doc_type      = gc_type
        bupla         = 'TEST'
        gstin         = '27AACCM1261A1Z3'
        odn           = gc_odn
        odn_date      = '20990101'
        proc_mode     = 'P'
        req_status    = 'QUEUED'
        attempt_count = 0
        created_by    = 'MOCK_TEST'
        created_on    = '20990101'
        created_at    = '120000'
        changed_on    = '20990101'
        changed_at    = '120000'
      )
    ).

    mo_cds->insert_test_data( lt_requests ).

    MODIFY ENTITIES OF zi_einv_rcm_req
      ENTITY rcmrequest
      CREATE BY \_payload
      FIELDS ( creationdate creationtime jsonpayload )
      WITH VALUE #(
        (
          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type
          %target = VALUE #(
            (
              %cid         = 'ORPHAN_PAYLOAD'
              creationdate = '20990101'
              creationtime = '120000'
              jsonpayload  = gc_json
            )
          )
        )
      )
      FAILED DATA(ls_modify_failed).

    cl_abap_unit_assert=>assert_initial( act = ls_modify_failed ).

    COMMIT ENTITIES IN SIMULATION MODE
      RESPONSE OF zi_einv_rcm_req
      FAILED DATA(ls_save_failed)
      REPORTED DATA(ls_save_reported).

    DATA(lv_save_rc) = sy-subrc.

    ROLLBACK ENTITIES.

    cl_abap_unit_assert=>assert_equals( exp = 4 act = lv_save_rc ).
    cl_abap_unit_assert=>assert_equals(
      exp = 1
      act = lines( ls_save_failed-requestpayload )
    ).

    DATA(lv_origin_message) = abap_false.
    LOOP AT ls_save_reported-requestpayload INTO DATA(ls_report).
      IF ls_report-%msg IS BOUND
         AND ls_report-%msg->if_message~get_text( ) =
               'Cannot attach JSON to a committed request.'.
        lv_origin_message = abap_true.
        EXIT.
      ENDIF.
    ENDLOOP.

    cl_abap_unit_assert=>assert_equals(
      exp = abap_true
      act = lv_origin_message
    ).
    assert_counts( iv_request = 1 iv_json = 0 iv_irn = 0 iv_log = 0 ).

  ENDMETHOD.

  METHOD stage_cleanup_fixture.

    "Create a simulated request without a payload to exercise early save.
    MODIFY ENTITIES OF zi_einv_rcm_req
      ENTITY rcmrequest
      CREATE FIELDS (
        companycode accountingdocument fiscalyear documenttype
        businessplace recipientgstin selfinvoicenumber selfinvoicedate
        processingmode requeststatus attemptcount
        createdby creationdate creationtime changeddate changedtime
      )
      WITH VALUE #(
        (
          %cid               = 'CLEANUP_REQUEST'
          companycode        = gc_bukrs
          accountingdocument = gc_docno
          fiscalyear         = gc_year
          documenttype       = gc_type
          businessplace      = 'TEST'
          recipientgstin     = '27AACCM1261A1Z3'
          selfinvoicenumber  = gc_odn
          selfinvoicedate    = '20990101'
          processingmode     = 'T'
          requeststatus      = 'SIMULATED'
          attemptcount       = 0
          createdby          = 'MOCK_TEST'
          creationdate       = '20990101'
          creationtime       = '120000'
          changeddate        = '20990101'
          changedtime        = '120000'
        )
      )
      FAILED DATA(ls_failed).

    cl_abap_unit_assert=>assert_initial( act = ls_failed ).

  ENDMETHOD.


  METHOD test_rap_claim_early_cleanup.

    prepare_mapping( ).
    verify_isolation( ).
    stage_cleanup_fixture( ).
    seed_cleanup_marker( ).

    COMMIT ENTITIES
      RESPONSE OF zi_einv_rcm_req
      FAILED DATA(ls_failed)
      REPORTED DATA(ls_reported).

    DATA(lv_save_rc) = sy-subrc.

    cl_abap_unit_assert=>assert_equals( exp = 4 act = lv_save_rc ).
    cl_abap_unit_assert=>assert_equals(
      exp = 1
      act = lines( ls_failed-rcmrequest )
    ).
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>gs_rap_claim
      msg = 'Early-save failure must clear the RAP claim marker.'
    ).

    ROLLBACK ENTITIES.

    assert_counts( iv_request = 0 iv_json = 0 iv_irn = 0 iv_log = 0 ).

    "The same key must be usable again in a clean transaction.
    stage_cleanup_fixture( ).
    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>gs_rap_claim
    ).
    ROLLBACK ENTITIES.

    assert_counts( iv_request = 0 iv_json = 0 iv_irn = 0 iv_log = 0 ).

  ENDMETHOD.


  METHOD test_rap_claim_rollback.

    prepare_mapping( ).
    verify_isolation( ).
    stage_cleanup_fixture( ).
    seed_cleanup_marker( ).

    ROLLBACK ENTITIES.

    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>gs_rap_claim
      msg = 'Consumer rollback must clear the RAP claim marker.'
    ).
    assert_counts( iv_request = 0 iv_json = 0 iv_irn = 0 iv_log = 0 ).

  ENDMETHOD.

ENDCLASS.


CLASS ltc_rap_claim_context DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS setup.
    METHODS teardown.
    METHODS test_entry_blocked FOR TESTING.
    METHODS test_key_and_phase FOR TESTING.
    METHODS test_marker_cannot_enable FOR TESTING.
    METHODS test_cleanup FOR TESTING.
    METHODS seed_marker
      IMPORTING
        is_request TYPE zi_einv_rcm_req
        iv_phase   TYPE c.
ENDCLASS.

CLASS ltc_rap_claim_context IMPLEMENTATION.

  METHOD setup.
    zcl_einv_rcm_result_tx=>clear_rap_claim_context( ).
  ENDMETHOD.

  METHOD teardown.
    zcl_einv_rcm_result_tx=>clear_rap_claim_context( ).
  ENDMETHOD.

  METHOD seed_marker.
    zcl_einv_rcm_result_tx=>gs_rap_claim = VALUE #(
      phase              = iv_phase
      client             = sy-mandt
      companycode        = is_request-companycode
      accountingdocument = is_request-accountingdocument
      fiscalyear         = is_request-fiscalyear
      documenttype       = is_request-documenttype
      created_by         = is_request-createdby
    ).
  ENDMETHOD.

  METHOD test_entry_blocked.
    TYPES ty_doc_types TYPE STANDARD TABLE OF zei_invrefnum-doc_type
      WITH EMPTY KEY.

    DATA(lt_doc_types) = VALUE ty_doc_types(
  ( 'RE' )
  ( 'VI' )
  ( 'RR' )
  ( 'VN' )
).

    LOOP AT lt_doc_types INTO DATA(lv_doc_type).
      DATA(ls_result) = zcl_einv_rcm_result_tx=>stage_rap_claim(
        im_bukrs = 'TST0'
        im_docno = '9999999999'
        im_year  = '2099'
        im_type  = lv_doc_type
      ).
      cl_abap_unit_assert=>assert_equals(
        exp = 'BLOCKED'
        act = ls_result-outcome
      ).
      cl_abap_unit_assert=>assert_initial( act = ls_result-claim_staged ).
      cl_abap_unit_assert=>assert_initial(
        act = zcl_einv_rcm_result_tx=>gs_rap_claim
      ).
    ENDLOOP.
  ENDMETHOD.

  METHOD test_key_and_phase.
    TYPES ty_doc_types TYPE STANDARD TABLE OF zei_invrefnum-doc_type
      WITH EMPTY KEY.

    DATA(lt_doc_types) = VALUE ty_doc_types(
  ( 'RE' )
  ( 'VI' )
  ( 'RR' )
  ( 'VN' )
).

    LOOP AT lt_doc_types INTO DATA(lv_doc_type).
      DATA(ls_request) = VALUE zi_einv_rcm_req(
        companycode        = 'TST0'
        accountingdocument = '9999999999'
        fiscalyear         = '2099'
        documenttype       = lv_doc_type
        createdby          = cl_abap_context_info=>get_user_technical_name( )
        processingmode     = 'P'
      ).

      seed_marker(
        is_request = ls_request
        iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_action
      ).

      cl_abap_unit_assert=>assert_equals(
        exp = abap_true
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_request
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_action
              )
      ).

      cl_abap_unit_assert=>assert_equals(
        exp = abap_false
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_request
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_save
              )
      ).

      DATA(ls_other) = ls_request.
      ls_other-accountingdocument = '9999999998'.

      cl_abap_unit_assert=>assert_equals(
        exp = abap_false
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_other
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_action
              )
      ).

      ls_other = ls_request.
      CLEAR ls_other-createdby.

      cl_abap_unit_assert=>assert_equals(
        exp = abap_false
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_other
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_action
              )
      ).

      zcl_einv_rcm_result_tx=>gs_rap_claim-phase =
        zcl_einv_rcm_result_tx=>gc_rap_claim_consumed.

      cl_abap_unit_assert=>assert_equals(
        exp = abap_false
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_request
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_action
              )
      ).
      cl_abap_unit_assert=>assert_equals(
        exp = abap_false
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_request
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_save
              )
      ).

      zcl_einv_rcm_result_tx=>gs_rap_claim-phase =
        zcl_einv_rcm_result_tx=>gc_rap_claim_save.

      cl_abap_unit_assert=>assert_equals(
        exp = abap_false
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_request
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_action
              )
      ).

      cl_abap_unit_assert=>assert_equals(
        exp = abap_true
        act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
                is_request = ls_request
                iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_save
              )
      ).
    ENDLOOP.
  ENDMETHOD.

  METHOD test_marker_cannot_enable.
    DATA(ls_request) = VALUE zi_einv_rcm_req(
      companycode        = 'TST0'
      accountingdocument = '9999999999'
      fiscalyear         = '2099'
      documenttype       = 'VI'
      createdby          = cl_abap_context_info=>get_user_technical_name( )
      processingmode     = 'P'
      requeststatus      = 'QUEUED'
    ).

    seed_marker(
      is_request = ls_request
      iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_action
    ).

    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm_result_tx=>authorize_claim_action(
              is_request = ls_request
            )
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = zcl_einv_rcm_result_tx=>gc_rap_claim_action
      act = zcl_einv_rcm_result_tx=>gs_rap_claim-phase
    ).

    ls_request-requeststatus = 'PROCESSING'.
    ls_request-attemptcount = 1.
    zcl_einv_rcm_result_tx=>gs_rap_claim-phase =
      zcl_einv_rcm_result_tx=>gc_rap_claim_save.

    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm_result_tx=>is_claim_save_owner(
              is_request = ls_request
            )
    ).
  ENDMETHOD.

  METHOD test_cleanup.
    DATA(ls_request) = VALUE zi_einv_rcm_req(
      companycode        = 'TST0'
      accountingdocument = '9999999999'
      fiscalyear         = '2099'
      documenttype       = 'RE'
      createdby          = cl_abap_context_info=>get_user_technical_name( )
      processingmode     = 'P'
    ).

    seed_marker(
      is_request = ls_request
      iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_save
    ).

    zcl_einv_rcm_result_tx=>clear_rap_claim_context( ).

    cl_abap_unit_assert=>assert_initial(
      act = zcl_einv_rcm_result_tx=>gs_rap_claim
    ).
    cl_abap_unit_assert=>assert_equals(
      exp = abap_false
      act = zcl_einv_rcm_result_tx=>matches_rap_claim_context(
              is_request = ls_request
              iv_phase   = zcl_einv_rcm_result_tx=>gc_rap_claim_save
            )
    ).
  ENDMETHOD.

ENDCLASS.

