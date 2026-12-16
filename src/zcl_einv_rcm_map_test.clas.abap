
CLASS zcl_einv_rcm_map_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.


  PRIVATE SECTION.

    CONSTANTS:

      gc_bukrs     TYPE bukrs
        VALUE '1000',

      gc_docno     TYPE zei_j_1ig_docno
        VALUE '5100000040',

      gc_year      TYPE gjahr
        VALUE '2026',

      gc_type      TYPE zei_invrefnum-doc_type
        VALUE 'RE',

      gc_irn       TYPE string
        VALUE
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',

      gc_separator TYPE string
        VALUE '=================================================='.


    TYPES:

      BEGIN OF ty_case,

        test_name       TYPE string,
        http_code       TYPE i,
        response        TYPE string,
        expected        TYPE c LENGTH 1,
        expected_status TYPE string,

      END OF ty_case,

      ty_cases TYPE STANDARD TABLE OF ty_case
        WITH EMPTY KEY.


    TYPES:

      BEGIN OF ty_counts,

        json_count    TYPE i,
        request_count TYPE i,
        irn_count     TYPE i,
        log_count     TYPE i,

      END OF ty_counts.


    METHODS get_counts

      RETURNING VALUE(rs_counts) TYPE ty_counts.


ENDCLASS.



CLASS ZCL_EINV_RCM_MAP_TEST IMPLEMENTATION.


  METHOD get_counts.


    SELECT COUNT( * )
      FROM ztsd_einv_json
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-json_count.


    SELECT COUNT( * )
      FROM zteinv_rcm_req
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-request_count.


    SELECT COUNT( * )
      FROM zei_invrefnum
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-irn_count.


    SELECT COUNT( * )
      FROM ztsd_ei_log
      WHERE bukrs    = @gc_bukrs
        AND docno    = @gc_docno
        AND doc_year = @gc_year
        AND doc_type = @gc_type
      INTO @rs_counts-log_count.


  ENDMETHOD.


  METHOD if_oo_adt_classrun~main.


    DATA:

      ls_request TYPE zi_einv_rcm_req,

      lv_passed  TYPE i,

      lv_failed  TYPE i,

      lv_test_ok TYPE abap_bool.


    out->write( gc_separator ).

    out->write(
      'RCM REQUEST AND RESPONSE MAPPING TEST'
    ).

    out->write(
      'SIMULATION ONLY - NO DATABASE COMMIT'
    ).

    out->write(
      'NO ACTUAL API POST'
    ).

    out->write( gc_separator ).


    TRY.


        "==============================================
        " STEP 01 - Initial database verification
        "==============================================

        DATA(ls_before) = get_counts( ).


        IF ls_before IS NOT INITIAL.

          out->write(
            'TEST STOPPED: Existing records found.'
          ).

          RETURN.

        ENDIF.


        out->write(
          'STEP 01 - INITIAL DATABASE STATE VALID'
        ).


        "==============================================
        " STEP 02 - Stage actual RAP request
        "==============================================

        MODIFY ENTITIES OF zi_billing_inv_rcm

          ENTITY rcminvoice

          EXECUTE stagesimulation

          FROM VALUE #(
            (
              companycode     = gc_bukrs
              billingdocument = gc_docno
              fiscalyear      = gc_year
            )
          )

          FAILED DATA(ls_action_failed)

          REPORTED DATA(ls_action_reported).


        IF ls_action_failed IS NOT INITIAL.


          LOOP AT ls_action_reported-rcminvoice
            INTO DATA(ls_action_message).

            IF ls_action_message-%msg IS BOUND.

              out->write(
                ls_action_message-%msg->if_message~get_text( )
              ).

            ENDIF.

          ENDLOOP.


          ROLLBACK ENTITIES.

          out->write(
            'RAP REQUEST STAGING FAILED'
          ).

          RETURN.


        ENDIF.


        out->write(
          'STEP 02 - RAP REQUEST STAGED'
        ).


        "==============================================
        " STEP 03 - Read actual processing request
        "==============================================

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

          RESULT DATA(lt_requests)

          FAILED DATA(ls_read_failed).


        IF ls_read_failed IS NOT INITIAL

           OR lines( lt_requests ) <> 1.


          ROLLBACK ENTITIES.

          out->write(
            'PROCESSING REQUEST READ FAILED'
          ).

          RETURN.


        ENDIF.


        ls_request =
          CORRESPONDING #( lt_requests[ 1 ] ).


        out->write(
          'STEP 03 - PROCESSING REQUEST READ'
        ).

        out->write(
          |Self-Invoice No.: { ls_request-selfinvoicenumber }|
        ).

        out->write(
          |Processing Mode : { ls_request-processingmode }|
        ).

        out->write(
          |Request Status  : { ls_request-requeststatus }|
        ).


        "==============================================
        " STEP 04 - Prepare mock response fixtures
        "==============================================

        DATA(lv_success_response) =

          `{"document_status":"SUCCESS",` &&

          `"govt_response":{"Success":"Y","Data":{` &&

          `"Irn":"` && gc_irn && `",` &&

          `"AckNo":123456789012345,` &&

          `"AckDt":"2026-12-01 15:30:00",` &&

          `"Status":"ACT",` &&

          `"SignedInvoice":"MOCK_SIGNED_INVOICE",` &&

          `"SignedQRCode":"MOCK_SIGNED_QR_CODE"` &&

          `}}}`.


        DATA(lv_rejection_response) =

          `{"document_status":"FAILED",` &&

          `"govt_response":{"Success":"N"},` &&

          `"error_response":{` &&

          `"code":"VALIDATION_ERROR",` &&

          `"message":"Mock GST validation rejection"` &&

          `}}`.


        DATA(lv_duplicate_response) =

          `{"document_status":"FAILED",` &&

          `"govt_response":{"Success":"N"},` &&

          `"error_response":{` &&

          `"code":"DUPLICATE_IRN",` &&

          `"message":"Mock duplicate IRN response"` &&

          `}}`.


        DATA(lv_incomplete_response) =

          `{"document_status":"SUCCESS",` &&

          `"govt_response":{"Success":"Y","Data":{` &&

          `"Irn":"` && gc_irn && `",` &&

          `"Status":"ACT"}}}`.


        DATA(lt_cases) = VALUE ty_cases(

          (
            test_name =
              '01 - Successful IRN response'

            http_code = 200

            response = lv_success_response

            expected = 'S'

            expected_status = 'MOCK_SUCCESS'
          )

          (
            test_name =
              '02 - GST validation rejection'

            http_code = 200

            response = lv_rejection_response

            expected = 'E'

            expected_status = 'MOCK_REJECTED'
          )

          (
            test_name =
              '03 - Duplicate IRN response'

            http_code = 200

            response = lv_duplicate_response

            expected = 'U'

            expected_status = 'MOCK_UNKNOWN'
          )

          (
            test_name =
              '04 - Connection timeout'

            http_code = 0

            response = ``

            expected = 'U'

            expected_status = 'MOCK_UNKNOWN'
          )

          (
            test_name =
              '05 - Incomplete success response'

            http_code = 200

            response = lv_incomplete_response

            expected = 'U'

            expected_status = 'MOCK_UNKNOWN'
          )

        ).


        "==============================================
        " STEP 05 - Execute mapping tests
        "==============================================

        LOOP AT lt_cases INTO DATA(ls_case).


          CLEAR lv_test_ok.


          out->write( gc_separator ).

          out->write( ls_case-test_name ).


          DATA(ls_mapping) =
            zcl_einv_rcm_result_map=>map_mock_response(

              is_request = ls_request

              im_http_code = ls_case-http_code

              im_response = ls_case-response

            ).


          out->write(
            |Expected: { ls_case-expected }|
          ).

          out->write(
            |Actual  : { ls_mapping-outcome }|
          ).

          out->write(
            |Message : { ls_mapping-message }|
          ).

          out->write(
            |Log Status: { ls_mapping-log_row-status }|
          ).


          "--------------------------------------------
          " Validate common mapping
          "--------------------------------------------

          lv_test_ok = xsdbool(

            ls_mapping-valid = abap_true

            AND ls_mapping-outcome =
                ls_case-expected

            AND ls_mapping-has_log =
                abap_true

            AND ls_mapping-log_row-bukrs =
                gc_bukrs

            AND ls_mapping-log_row-docno =
                gc_docno

            AND ls_mapping-log_row-doc_year =
                gc_year

            AND ls_mapping-log_row-doc_type =
                gc_type

            AND ls_mapping-log_row-method =
                'MOCK_GENERATE_IRN'

            AND ls_mapping-log_row-status =
                ls_case-expected_status

            AND ls_mapping-log_row-message
                IS NOT INITIAL

          ).


          "--------------------------------------------
          " Validate successful IRN structure
          "--------------------------------------------

          IF ls_case-expected = 'S'.


            IF ls_mapping-has_irn <> abap_true

               OR ls_mapping-irn_row-bukrs <>
                  gc_bukrs

               OR ls_mapping-irn_row-docno <>
                  gc_docno

               OR ls_mapping-irn_row-doc_year <>
                  gc_year

               OR ls_mapping-irn_row-doc_type <>
                  gc_type

               OR ls_mapping-irn_row-bupla <>
                  ls_request-businessplace

               OR ls_mapping-irn_row-odn <>
                  ls_request-selfinvoicenumber

               OR ls_mapping-irn_row-odn_date <>
                  ls_request-selfinvoicedate

               OR ls_mapping-irn_row-irn <>
                  gc_irn

               OR ls_mapping-irn_row-ack_no <>
                  '123456789012345'

               OR ls_mapping-irn_row-ack_date <>
                  '2026-12-01 15:30:00'

               OR ls_mapping-irn_row-irn_status <>
                  'ACT'

               OR CONV i(
                    ls_mapping-irn_row-version ) <> 1

               OR ls_mapping-irn_row-signed_inv <>
                  'MOCK_SIGNED_INVOICE'

               OR ls_mapping-irn_row-signed_qrcode <>
                  'MOCK_SIGNED_QR_CODE'.


              lv_test_ok = abap_false.


            ENDIF.


            out->write(
              |IRN Length: { strlen(
                ls_mapping-irn_row-irn ) }|
            ).

            out->write(
              |Ack No: { ls_mapping-irn_row-ack_no }|
            ).

            out->write(
              |Ack Date: { ls_mapping-irn_row-ack_date }|
            ).

            out->write(
              |IRN Status: { ls_mapping-irn_row-irn_status }|
            ).


          ELSE.


            "No IRN structure for E or U outcome

            IF ls_mapping-has_irn <> abap_false

               OR ls_mapping-irn_row IS NOT INITIAL.


              lv_test_ok = abap_false.


            ENDIF.


            out->write(
              'No IRN structure expected.'
            ).


          ENDIF.


          IF lv_test_ok = abap_true.

            lv_passed = lv_passed + 1.

            out->write(
              'TEST RESULT: PASSED'
            ).

          ELSE.

            lv_failed = lv_failed + 1.

            out->write(
              'TEST RESULT: FAILED'
            ).

          ENDIF.


        ENDLOOP.


        "==============================================
        " STEP 06 - Productive mode safety test
        "==============================================

        out->write( gc_separator ).

        out->write(
          '06 - Productive request rejected'
        ).


        DATA(ls_invalid_request) = ls_request.

        ls_invalid_request-processingmode = 'P'.


        DATA(ls_invalid_mapping) =
          zcl_einv_rcm_result_map=>map_mock_response(

            is_request = ls_invalid_request

            im_http_code = 200

            im_response = lv_success_response

          ).


        out->write(
          ls_invalid_mapping-message
        ).


        IF ls_invalid_mapping-valid = abap_false

           AND ls_invalid_mapping-has_irn = abap_false

           AND ls_invalid_mapping-has_log = abap_false

           AND ls_invalid_mapping-irn_row IS INITIAL

           AND ls_invalid_mapping-log_row IS INITIAL.


          lv_passed = lv_passed + 1.

          out->write(
            'TEST RESULT: PASSED'
          ).


        ELSE.


          lv_failed = lv_failed + 1.

          out->write(
            'TEST RESULT: FAILED'
          ).


        ENDIF.


        "==============================================
        " STEP 07 - Verify original request save
        "==============================================

        COMMIT ENTITIES IN SIMULATION MODE

          RESPONSE OF zi_billing_inv_rcm

          FAILED DATA(ls_invoice_failed)

          REPORTED DATA(ls_invoice_reported)

          RESPONSE OF zi_einv_rcm_req

          FAILED DATA(ls_request_failed)

          REPORTED DATA(ls_request_reported).


        DATA(lv_save_subrc) = sy-subrc.


        out->write( gc_separator ).

        out->write(
          |Save Return Code: { lv_save_subrc }|
        ).


        "==============================================
        " STEP 08 - Always clear RAP buffers
        "==============================================

        ROLLBACK ENTITIES.


        out->write(
          'RAP TRANSACTION CLEARED'
        ).


        "==============================================
        " STEP 09 - Final database verification
        "==============================================

        DATA(ls_after) = get_counts( ).


        out->write(
          |Permanent JSON Records   : { ls_after-json_count }|
        ).

        out->write(
          |Permanent Request Records: { ls_after-request_count }|
        ).

        out->write(
          |Permanent IRN Records    : { ls_after-irn_count }|
        ).

        out->write(
          |Permanent Log Records    : { ls_after-log_count }|
        ).


        "==============================================
        " STEP 10 - Final test summary
        "==============================================

        out->write( gc_separator ).

        out->write(
          'FINAL TEST SUMMARY'
        ).

        out->write(
          'Total Tests  : 6'
        ).

        out->write(
          |Passed Tests : { lv_passed }|
        ).

        out->write(
          |Failed Tests : { lv_failed }|
        ).


        IF lv_passed = 6

           AND lv_failed = 0

           AND lv_save_subrc = 0

           AND ls_invoice_failed IS INITIAL

           AND ls_request_failed IS INITIAL

           AND ls_after = ls_before.


          out->write(
            'FINAL TEST RESULT: SUCCESS'
          ).


        ELSE.


          out->write(
            'FINAL TEST RESULT: FAILED'
          ).


        ENDIF.


      CATCH cx_root INTO DATA(lx_error).


        ROLLBACK ENTITIES.


        out->write(
          |Technical Error: { lx_error->get_text( ) }|
        ).

        out->write(
          'FINAL TEST RESULT: FAILED'
        ).


    ENDTRY.


    out->write( gc_separator ).

    out->write(
      'No actual API POST executed.'
    ).

    out->write(
      'No actual IRN generated.'
    ).

    out->write( gc_separator ).


  ENDMETHOD.
ENDCLASS.
