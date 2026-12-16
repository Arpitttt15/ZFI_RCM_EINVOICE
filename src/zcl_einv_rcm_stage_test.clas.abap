
CLASS zcl_einv_rcm_stage_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

ENDCLASS.



CLASS ZCL_EINV_RCM_STAGE_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    CONSTANTS:
      lc_bukrs TYPE bukrs VALUE '1000',
      lc_docno TYPE zei_j_1ig_docno VALUE '5100000040',
      lc_year  TYPE gjahr VALUE '2026',
      lc_type  TYPE zei_invrefnum-doc_type VALUE 'RE',

      lc_separator TYPE string
        VALUE '=================================================='.

    out->write( lc_separator ).
    out->write( 'RCM REQUEST DEEP CREATE TEST' ).
    out->write( 'SIMULATION ONLY - NO DATABASE COMMIT' ).
    out->write( 'NO ACTUAL API POST' ).
    out->write( lc_separator ).

    TRY.

        "==============================================
        " STEP 01 - Initial database verification
        "==============================================

        SELECT COUNT( * )
          FROM ztsd_einv_json
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @lc_type
          INTO @DATA(lv_json_count).

        SELECT COUNT( * )
          FROM zteinv_rcm_req
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @lc_type
          INTO @DATA(lv_req_count).

        IF lv_json_count > 0 OR lv_req_count > 0.

          out->write(
            'TEST STOPPED: Existing records found.'
          ).

          RETURN.

        ENDIF.

        out->write(
          'STEP 01 - INITIAL DATABASE STATE VALID'
        ).


        DATA(lo_request) =
          NEW zcl_einv_rcm_request( ).


        "==============================================
        " STEP 02 - First deep create request
        "==============================================

        DATA(ls_first) = lo_request->stage_simulation(
          im_bukrs = lc_bukrs
          im_docno = lc_docno
          im_year  = lc_year
        ).

        out->write(
          |First Request Status: { ls_first-status }|
        ).

        out->write( ls_first-message ).

        IF ls_first-status <>
           zcl_einv_rcm_request=>gc_success.

          ROLLBACK ENTITIES.

          out->write( 'FINAL TEST RESULT: FAILED' ).
          RETURN.

        ENDIF.

        out->write(
          'STEP 02 - DEEP CREATE SUCCESSFUL'
        ).

        out->write(
          |Self-Invoice No.: { ls_first-odn }|
        ).

        out->write(
          |Recipient GSTIN: { ls_first-gstin }|
        ).

        out->write(
          |JSON Length: { strlen(
            ls_first-json_payload ) }|
        ).


        "==============================================
        " STEP 03 - Duplicate request
        "==============================================

        DATA(ls_second) = lo_request->stage_simulation(
          im_bukrs = lc_bukrs
          im_docno = lc_docno
          im_year  = lc_year
        ).

        out->write(
          |Second Request Status: { ls_second-status }|
        ).

        out->write( ls_second-message ).

        IF ls_second-status <>
           zcl_einv_rcm_request=>gc_duplicate.

          ROLLBACK ENTITIES.

          out->write(
            'FINAL TEST RESULT: DUPLICATE CHECK FAILED'
          ).

          RETURN.

        ENDIF.

        out->write(
          'STEP 03 - DUPLICATE REQUEST BLOCKED'
        ).


        "==============================================
        " STEP 04 - Read dependent JSON
        "==============================================

        READ ENTITIES OF zi_einv_rcm_req

          ENTITY RcmRequest BY \_Payload

          FIELDS ( JsonPayload )

          WITH VALUE #(
            (
              CompanyCode        = lc_bukrs
              AccountingDocument = lc_docno
              FiscalYear         = lc_year
              DocumentType       = lc_type
            )
          )

          RESULT DATA(lt_payload)
          FAILED DATA(ls_payload_failed).

        IF ls_payload_failed IS NOT INITIAL
           OR lines( lt_payload ) <> 1.

          ROLLBACK ENTITIES.

          out->write( 'Dependent JSON read failed.' ).
          out->write( 'FINAL TEST RESULT: FAILED' ).

          RETURN.

        ENDIF.

        IF lt_payload[ 1 ]-JsonPayload <>
           ls_first-json_payload.

          ROLLBACK ENTITIES.

          out->write( 'JSON content mismatch.' ).
          out->write( 'FINAL TEST RESULT: FAILED' ).

          RETURN.

        ENDIF.

        out->write(
          'STEP 04 - DEPENDENT JSON VERIFIED'
        ).


        "==============================================
        " STEP 05 - Read processing request
        "==============================================

        READ ENTITIES OF zi_einv_rcm_req

          ENTITY RcmRequest

          ALL FIELDS

          WITH VALUE #(
            (
              CompanyCode        = lc_bukrs
              AccountingDocument = lc_docno
              FiscalYear         = lc_year
              DocumentType       = lc_type
            )
          )

          RESULT DATA(lt_req)
          FAILED DATA(ls_req_failed).

        IF ls_req_failed IS NOT INITIAL
           OR lines( lt_req ) <> 1.

          ROLLBACK ENTITIES.

          out->write( 'Request buffer read failed.' ).
          out->write( 'FINAL TEST RESULT: FAILED' ).

          RETURN.

        ENDIF.

        DATA(ls_req) = lt_req[ 1 ].

        IF ls_req-ProcessingMode <> 'T'
           OR ls_req-RequestStatus <> 'SIMULATED'
           OR ls_req-AttemptCount <> 0
           OR ls_req-SelfInvoiceNumber <> ls_first-odn
           OR ls_req-SelfInvoiceDate <> ls_first-odn_date
           OR ls_req-RecipientGSTIN <> ls_first-gstin
           OR ls_req-BusinessPlace <> ls_first-businessplace.

          ROLLBACK ENTITIES.

          out->write( 'Request buffer mismatch.' ).
          out->write( 'FINAL TEST RESULT: FAILED' ).

          RETURN.

        ENDIF.

        out->write(
          'STEP 05 - ROOT REQUEST VERIFIED'
        ).

        out->write(
          |Processing Mode: { ls_req-ProcessingMode }|
        ).

        out->write(
          |Request Status : { ls_req-RequestStatus }|
        ).

        out->write(
          |Attempt Count  : { ls_req-AttemptCount }|
        ).


        "==============================================
        " STEP 06 - Other document restriction
        "==============================================

        DATA(ls_other) = lo_request->stage_simulation(
          im_bukrs = lc_bukrs
          im_docno = '1900000013'
          im_year  = lc_year
        ).

        IF ls_other-status <>
           zcl_einv_rcm_request=>gc_error.

          ROLLBACK ENTITIES.

          out->write( 'Document restriction failed.' ).
          out->write( 'FINAL TEST RESULT: FAILED' ).

          RETURN.

        ENDIF.

        out->write(
          'STEP 06 - NON-TEST DOCUMENT BLOCKED'
        ).


        "==============================================
        " STEP 07 - Simulate single BO save sequence
        "==============================================

        COMMIT ENTITIES IN SIMULATION MODE

          RESPONSE OF zi_einv_rcm_req

          FAILED DATA(ls_save_failed)
          REPORTED DATA(ls_save_reported).

        DATA(lv_save_subrc) = sy-subrc.

        out->write(
          |Save Return Code: { lv_save_subrc }|
        ).

        LOOP AT ls_save_reported-rcmrequest
          INTO DATA(ls_report).

          IF ls_report-%msg IS BOUND.

            out->write(
              ls_report-%msg->if_message~get_text( )
            ).

          ENDIF.

        ENDLOOP.

        LOOP AT ls_save_reported-requestpayload
          INTO DATA(ls_payload_report).

          IF ls_payload_report-%msg IS BOUND.

            out->write(
              ls_payload_report-%msg->if_message~get_text( )
            ).

          ENDIF.

        ENDLOOP.

        IF lv_save_subrc <> 0
           OR ls_save_failed IS NOT INITIAL.

          ROLLBACK ENTITIES.

          out->write( 'SAVE SIMULATION FAILED' ).
          out->write( 'FINAL TEST RESULT: FAILED' ).

          RETURN.

        ENDIF.

        out->write(
          'STEP 07 - COMPOSITION SAVE SIMULATION SUCCESSFUL'
        ).


        "==============================================
        " STEP 08 - Rollback complete composition
        "==============================================

        ROLLBACK ENTITIES.

        out->write(
          'STEP 08 - RAP TRANSACTION CLEARED'
        ).


        "==============================================
        " STEP 09 - Verify database remains unchanged
        "==============================================

        SELECT COUNT( * )
          FROM ztsd_einv_json
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @lc_type
          INTO @lv_json_count.

        SELECT COUNT( * )
          FROM zteinv_rcm_req
          WHERE bukrs    = @lc_bukrs
            AND docno    = @lc_docno
            AND doc_year = @lc_year
            AND doc_type = @lc_type
          INTO @lv_req_count.

        out->write(
          |Permanent JSON Records   : { lv_json_count }|
        ).

        out->write(
          |Permanent Request Records: { lv_req_count }|
        ).

        IF lv_json_count = 0 AND lv_req_count = 0.

          out->write(
            'STEP 09 - NO PERMANENT DATABASE RECORDS'
          ).

          out->write( 'FINAL TEST RESULT: SUCCESS' ).

        ELSE.

          out->write( 'FINAL TEST RESULT: FAILED' ).

        ENDIF.


      CATCH cx_root INTO DATA(lx_error).

        ROLLBACK ENTITIES.

        out->write(
          |Technical Error: { lx_error->get_text( ) }|
        ).

        out->write( 'FINAL TEST RESULT: FAILED' ).

    ENDTRY.

    out->write( lc_separator ).
    out->write( 'No actual API POST executed.' ).
    out->write( 'No actual IRN generated.' ).
    out->write( lc_separator ).

  ENDMETHOD.
ENDCLASS.
