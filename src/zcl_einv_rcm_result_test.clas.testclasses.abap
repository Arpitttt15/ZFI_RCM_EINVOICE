
CLASS ltc_result_store DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.

    CLASS-DATA go_environment
      TYPE REF TO if_osql_test_environment.

    TYPES ty_outcome TYPE c LENGTH 1.

    CONSTANTS:

      gc_bukrs    TYPE zei_invrefnum-bukrs
        VALUE '1000',

      gc_docno    TYPE zei_invrefnum-docno
        VALUE '5100000040',

      gc_year     TYPE zei_invrefnum-doc_year
        VALUE '2026',

      gc_doc_type TYPE zei_invrefnum-doc_type
        VALUE 'RE',

      gc_bupla    TYPE zei_invrefnum-bupla
        VALUE '1027',

      gc_odn      TYPE string
        VALUE '5100000040100026',

      gc_irn      TYPE string
        VALUE
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',

      gc_ackno    TYPE string
        VALUE '123456789012345',

      gc_ackdt    TYPE string
        VALUE '2026-12-01 15:30:00'.


    CLASS-METHODS:

      class_setup,

      class_teardown.


    METHODS:

      setup,

      test_success   FOR TESTING,

      test_rejection FOR TESTING,

      test_unknown   FOR TESTING,

      test_duplicate FOR TESTING.


    METHODS simulate_write

      IMPORTING
        iv_outcome        TYPE ty_outcome

      RETURNING
        VALUE(rv_written) TYPE abap_bool.


    METHODS assert_counts

      IMPORTING
        iv_irn_count TYPE i
        iv_log_count TYPE i.


    METHODS assert_log

      IMPORTING
        iv_status TYPE string.

    METHODS test_duplicate_log FOR TESTING.


ENDCLASS.



CLASS ltc_result_store IMPLEMENTATION.


  METHOD class_setup.

    "Redirect SQL access to isolated test doubles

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

    ENDIF.

  ENDMETHOD.



  METHOD setup.

    "Every test starts with empty test doubles

    go_environment->clear_doubles( ).

  ENDMETHOD.





  METHOD simulate_write.

    DATA:
      ls_request   TYPE zi_einv_rcm_req,
      ls_irn       TYPE zei_invrefnum,
      ls_log       TYPE ztsd_ei_log,
      lv_response  TYPE string,
      lv_http_code TYPE i.

    rv_written = abap_false.


    "==================================================
    " STEP 01 - Mandatory SQL test environment
    "==================================================

    IF go_environment IS NOT BOUND.

      cl_abap_unit_assert=>fail(
        msg = 'SQL test environment is not available.'
      ).

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Prepare isolated processing request
    "==================================================

    ls_request-companycode =
      gc_bukrs.

    ls_request-accountingdocument =
      gc_docno.

    ls_request-fiscalyear =
      gc_year.

    ls_request-documenttype =
      gc_doc_type.

    ls_request-businessplace =
      gc_bupla.

    ls_request-recipientgstin =
      '27AACCM1261A1Z3'.

    ls_request-selfinvoicenumber =
      gc_odn.

    ls_request-selfinvoicedate =
      '20260504'.

    ls_request-processingmode = 'T'.

    ls_request-requeststatus = 'SIMULATED'.

    ls_request-attemptcount = 0.


    "==================================================
    " STEP 03 - Prepare mock API response
    "==================================================

    lv_http_code = 200.


    CASE iv_outcome.


      WHEN 'S'.

        lv_response =

          `{"document_status":"SUCCESS",` &&

          `"govt_response":{"Success":"Y","Data":{` &&

          `"Irn":"` && gc_irn && `",` &&

          `"AckNo":123456789012345,` &&

          `"AckDt":"` && gc_ackdt && `",` &&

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

        "Simulate connection timeout

        lv_http_code = 0.

        CLEAR lv_response.


      WHEN OTHERS.

        RETURN.


    ENDCASE.


    "==================================================
    " STEP 04 - Existing IRN duplicate protection
    "
    " All SQL access is redirected to test doubles
    "==================================================

    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_doc_type
      INTO @DATA(lv_existing_irn).


    IF lv_existing_irn > 0.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Existing log duplicate protection
    "==================================================

    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_doc_type
      INTO @DATA(lv_existing_log).


    IF lv_existing_log > 0.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 06 - Execute reusable result mapping
    "
    " Parser and mapping logic are centralized
    "==================================================

    DATA(ls_mapping) =
      zcl_einv_rcm_result_map=>map_mock_response(

        is_request = ls_request

        im_http_code = lv_http_code

        im_response = lv_response

      ).


    "==================================================
    " STEP 07 - Validate mapping result
    "==================================================

    cl_abap_unit_assert=>assert_equals(

      act = ls_mapping-valid

      exp = abap_true

      msg = ls_mapping-message

    ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_mapping-outcome

      exp = iv_outcome

      msg = 'Unexpected response mapping outcome'

    ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_mapping-has_log

      exp = abap_true

      msg = 'Processing log mapping is missing'

    ).


    IF ls_mapping-valid <> abap_true

       OR ls_mapping-outcome <> iv_outcome

       OR ls_mapping-has_log <> abap_true.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 08 - Validate IRN creation requirement
    "==================================================

    IF iv_outcome = 'S'.

      cl_abap_unit_assert=>assert_equals(

        act = ls_mapping-has_irn

        exp = abap_true

        msg = 'Successful response requires IRN data'

      ).


      IF ls_mapping-has_irn <> abap_true.

        RETURN.

      ENDIF.


    ELSE.

      cl_abap_unit_assert=>assert_equals(

        act = ls_mapping-has_irn

        exp = abap_false

        msg = 'Unsuccessful response must not create IRN'

      ).


      cl_abap_unit_assert=>assert_initial(

        act = ls_mapping-irn_row

        msg = 'Unexpected IRN structure'

      ).


      IF ls_mapping-has_irn = abap_true

         OR ls_mapping-irn_row IS NOT INITIAL.

        RETURN.

      ENDIF.

    ENDIF.


    "==================================================
    " STEP 09 - Insert IRN into SQL test double
    "==================================================

    IF ls_mapping-has_irn = abap_true.


      ls_irn = ls_mapping-irn_row.


      INSERT zei_invrefnum FROM @ls_irn.


      DATA(lv_irn_subrc) = sy-subrc.


      cl_abap_unit_assert=>assert_equals(

        act = lv_irn_subrc

        exp = 0

        msg = 'Mock IRN insertion failed'

      ).


      IF lv_irn_subrc <> 0.

        RETURN.

      ENDIF.


    ENDIF.


    "==================================================
    " STEP 10 - Insert log into SQL test double
    "==================================================

    ls_log = ls_mapping-log_row.


    INSERT ztsd_ei_log FROM @ls_log.


    DATA(lv_log_subrc) = sy-subrc.


    cl_abap_unit_assert=>assert_equals(

      act = lv_log_subrc

      exp = 0

      msg = 'Mock log insertion failed'

    ).


    IF lv_log_subrc <> 0.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 11 - Successful isolated persistence
    "
    " NO COMMIT WORK
    " NO COMMIT ENTITIES
    " NO ACTUAL HTTP REQUEST
    "==================================================

    rv_written = abap_true.


  ENDMETHOD.





  METHOD assert_counts.


    SELECT COUNT( * )

      FROM zei_invrefnum

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_doc_type

      INTO @DATA(lv_irn_count).


    SELECT COUNT( * )

      FROM ztsd_ei_log

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_doc_type

      INTO @DATA(lv_log_count).


    cl_abap_unit_assert=>assert_equals(
      act = lv_irn_count
      exp = iv_irn_count
      msg = 'Unexpected IRN record count'
    ).


    cl_abap_unit_assert=>assert_equals(
      act = lv_log_count
      exp = iv_log_count
      msg = 'Unexpected log record count'
    ).


  ENDMETHOD.



  METHOD assert_log.


    SELECT SINGLE status,
                  message,
                  method

      FROM ztsd_ei_log

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_doc_type

      INTO @DATA(ls_log).


    cl_abap_unit_assert=>assert_equals(
      act = sy-subrc
      exp = 0
      msg = 'Mock log record not found'
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_log-status )
      exp = iv_status
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_log-method )
      exp = `MOCK_GENERATE_IRN`
    ).


    cl_abap_unit_assert=>assert_not_initial(
      act = ls_log-message
    ).


  ENDMETHOD.



  METHOD test_success.


    "Successful mock response

    cl_abap_unit_assert=>assert_equals(
      act = simulate_write( iv_outcome = 'S' )
      exp = abap_true
    ).


    assert_counts(
      iv_irn_count = 1
      iv_log_count = 1
    ).


    SELECT SINGLE *

      FROM zei_invrefnum

      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_doc_type

      INTO @DATA(ls_saved).


    cl_abap_unit_assert=>assert_equals(
      act = sy-subrc
      exp = 0
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_saved-odn )
      exp = gc_odn
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_saved-irn )
      exp = gc_irn
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_saved-ack_no )
      exp = gc_ackno
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV string( ls_saved-ack_date )
      exp = gc_ackdt
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_saved-irn_status
      exp = 'ACT'
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_saved-bupla
      exp = gc_bupla
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV i( ls_saved-version )
      exp = 1
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_saved-odn_date
      exp = CONV d( '20260504' )
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_saved-signed_inv
      exp = `MOCK_SIGNED_INVOICE`
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_saved-signed_qrcode
      exp = `MOCK_SIGNED_QR_CODE`
    ).


    assert_log(
      iv_status = 'MOCK_SUCCESS'
    ).


  ENDMETHOD.



  METHOD test_rejection.


    cl_abap_unit_assert=>assert_equals(
      act = simulate_write( iv_outcome = 'E' )
      exp = abap_true
    ).


    assert_counts(
      iv_irn_count = 0
      iv_log_count = 1
    ).


    assert_log(
      iv_status = 'MOCK_REJECTED'
    ).


  ENDMETHOD.



  METHOD test_unknown.


    cl_abap_unit_assert=>assert_equals(
      act = simulate_write( iv_outcome = 'U' )
      exp = abap_true
    ).


    assert_counts(
      iv_irn_count = 0
      iv_log_count = 1
    ).


    assert_log(
      iv_status = 'MOCK_UNKNOWN'
    ).


  ENDMETHOD.



  METHOD test_duplicate.


    "First simulated request

    cl_abap_unit_assert=>assert_equals(
      act = simulate_write( iv_outcome = 'S' )
      exp = abap_true
    ).


    "Second simulated request must be blocked

    cl_abap_unit_assert=>assert_equals(
      act = simulate_write( iv_outcome = 'S' )
      exp = abap_false
    ).


    "Only one IRN and one log must exist

    assert_counts(
      iv_irn_count = 1
      iv_log_count = 1
    ).


    assert_log(
      iv_status = 'MOCK_SUCCESS'
    ).


  ENDMETHOD.

  METHOD test_duplicate_log.

    "First request returns unknown outcome

    cl_abap_unit_assert=>assert_equals(
      act = simulate_write( iv_outcome = 'U' )
      exp = abap_true
    ).

    "Second request must be blocked by existing log

    cl_abap_unit_assert=>assert_equals(
      act = simulate_write( iv_outcome = 'S' )
      exp = abap_false
    ).

    "No IRN and only one existing log

    assert_counts(
      iv_irn_count = 0
      iv_log_count = 1
    ).

    assert_log(
      iv_status = 'MOCK_UNKNOWN'
    ).

  ENDMETHOD.


ENDCLASS.

