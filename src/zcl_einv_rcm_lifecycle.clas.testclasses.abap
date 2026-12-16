
CLASS ltc_lifecycle DEFINITION
  FINAL
  FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.


  PRIVATE SECTION.

    DATA:

      mo_lifecycle TYPE REF TO
        zcl_einv_rcm_lifecycle,

      ms_request TYPE zi_einv_rcm_req.


    CONSTANTS gc_irn TYPE string
      VALUE
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'.


    METHODS:

      setup,

      test_success FOR TESTING,

      test_rejection FOR TESTING,

      test_timeout FOR TESTING,

      test_duplicate_irn FOR TESTING,

      test_duplicate_start FOR TESTING,

      test_complete_before_start FOR TESTING,

      test_productive_block FOR TESTING.


    METHODS start_processing.


    METHODS get_success_response

      RETURNING
        VALUE(rv_response) TYPE string.


ENDCLASS.



CLASS ltc_lifecycle IMPLEMENTATION.


  METHOD setup.


    mo_lifecycle =
      NEW zcl_einv_rcm_lifecycle( ).


    ms_request = VALUE #(

      CompanyCode        = '1000'

      AccountingDocument = '5100000040'

      FiscalYear         = '2026'

      DocumentType       = 'RE'

      BusinessPlace      = '1027'

      RecipientGSTIN     = '27AACCM1261A1Z3'

      SelfInvoiceNumber  = '5100000040100026'

      SelfInvoiceDate    = '20260504'

      ProcessingMode     = 'T'

      RequestStatus      = 'SIMULATED'

      AttemptCount       = 0

    ).


  ENDMETHOD.



  METHOD get_success_response.


    rv_response =

      `{"document_status":"SUCCESS",` &&

      `"govt_response":{"Success":"Y","Data":{` &&

      `"Irn":"` && gc_irn && `",` &&

      `"AckNo":123456789012345,` &&

      `"AckDt":"2026-12-01 15:30:00",` &&

      `"Status":"ACT",` &&

      `"SignedInvoice":"MOCK_SIGNED_INVOICE",` &&

      `"SignedQRCode":"MOCK_SIGNED_QR_CODE"` &&

      `}}}`.


  ENDMETHOD.



  METHOD start_processing.


    DATA(ls_result) =
      mo_lifecycle->start_simulation(
        is_request = ms_request
      ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_result-accepted

      exp = abap_true

      msg = ls_result-message

    ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_result-status

      exp = zcl_einv_rcm_lifecycle=>gc_processing

    ).


    cl_abap_unit_assert=>assert_equals(

      act = ls_result-attempt_count

      exp = 1

    ).


  ENDMETHOD.



  METHOD test_success.


    start_processing( ).


    DATA(ls_result) =

      mo_lifecycle->complete_simulation(

        im_http_code = 200

        im_response = get_success_response( )

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-accepted
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_lifecycle=>gc_success
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-attempt_count
      exp = 1
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-valid
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-has_irn
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = CONV string(
              ls_result-mapping-irn_row-irn )
      exp = gc_irn
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-log_row-status
      exp = `MOCK_SUCCESS`
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-reconciliation_required
      exp = abap_false
    ).


    "Repeated response must be blocked

    DATA(ls_duplicate) =

      mo_lifecycle->complete_simulation(

        im_http_code = 200

        im_response = get_success_response( )

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_duplicate-accepted
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_duplicate-status
      exp = zcl_einv_rcm_lifecycle=>gc_success
    ).


    cl_abap_unit_assert=>assert_initial(
      act = ls_duplicate-mapping
    ).


    "Repeated start after success must also be blocked

    DATA(ls_restart) =
      mo_lifecycle->start_simulation(
        is_request = ms_request
      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_restart-accepted
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_restart-attempt_count
      exp = 1
    ).


  ENDMETHOD.



  METHOD test_rejection.


    start_processing( ).


    DATA(lv_response) =

      `{"document_status":"FAILED",` &&

      `"govt_response":{"Success":"N"},` &&

      `"error_response":{` &&

      `"code":"VALIDATION_ERROR",` &&

      `"message":"Mock GST validation rejection"` &&

      `}}`.


    DATA(ls_result) =

      mo_lifecycle->complete_simulation(

        im_http_code = 200

        im_response = lv_response

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-accepted
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_lifecycle=>gc_rejected
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-has_irn
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_initial(
      act = ls_result-mapping-irn_row
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-log_row-status
      exp = `MOCK_REJECTED`
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-reconciliation_required
      exp = abap_false
    ).


    DATA(ls_retry) =
      mo_lifecycle->start_simulation(
        is_request = ms_request
      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_retry-accepted
      exp = abap_false
    ).


  ENDMETHOD.



  METHOD test_timeout.


    start_processing( ).


    DATA(ls_result) =

      mo_lifecycle->complete_simulation(

        im_http_code = 0

        im_response = ``

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-accepted
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_lifecycle=>gc_unknown
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-reconciliation_required
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-has_irn
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_initial(
      act = ls_result-mapping-irn_row
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-log_row-status
      exp = `MOCK_UNKNOWN`
    ).


    "Automatic retry after unknown outcome is prohibited

    DATA(ls_retry) =
      mo_lifecycle->start_simulation(
        is_request = ms_request
      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_retry-accepted
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_retry-status
      exp = zcl_einv_rcm_lifecycle=>gc_unknown
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_retry-attempt_count
      exp = 1
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_retry-reconciliation_required
      exp = abap_true
    ).


  ENDMETHOD.



  METHOD test_duplicate_irn.


    start_processing( ).


    DATA(lv_response) =

      `{"document_status":"FAILED",` &&

      `"govt_response":{"Success":"N"},` &&

      `"error_response":{` &&

      `"code":"DUPLICATE_IRN",` &&

      `"message":"Mock duplicate IRN response"` &&

      `}}`.


    DATA(ls_result) =

      mo_lifecycle->complete_simulation(

        im_http_code = 200

        im_response = lv_response

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-accepted
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_lifecycle=>gc_unknown
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-reconciliation_required
      exp = abap_true
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-has_irn
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-mapping-log_row-status
      exp = `MOCK_UNKNOWN`
    ).


  ENDMETHOD.



  METHOD test_duplicate_start.


    start_processing( ).


    DATA(ls_result) =
      mo_lifecycle->start_simulation(
        is_request = ms_request
      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-accepted
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_lifecycle=>gc_processing
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-attempt_count
      exp = 1
    ).


  ENDMETHOD.



  METHOD test_complete_before_start.


    DATA(ls_result) =

      mo_lifecycle->complete_simulation(

        im_http_code = 200

        im_response = get_success_response( )

      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-accepted
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_lifecycle=>gc_not_started
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-attempt_count
      exp = 0
    ).


    cl_abap_unit_assert=>assert_initial(
      act = ls_result-mapping
    ).


  ENDMETHOD.



  METHOD test_productive_block.


    DATA(ls_request) = ms_request.

    ls_request-ProcessingMode = 'P'.


    DATA(ls_result) =
      mo_lifecycle->start_simulation(
        is_request = ls_request
      ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-accepted
      exp = abap_false
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-status
      exp = zcl_einv_rcm_lifecycle=>gc_not_started
    ).


    cl_abap_unit_assert=>assert_equals(
      act = ls_result-attempt_count
      exp = 0
    ).


    cl_abap_unit_assert=>assert_initial(
      act = ls_result-mapping
    ).


    "Valid simulation must still be possible
    "after an invalid request is rejected

    start_processing( ).


  ENDMETHOD.


ENDCLASS.

