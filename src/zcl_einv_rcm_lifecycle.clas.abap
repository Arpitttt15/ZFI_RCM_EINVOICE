
CLASS zcl_einv_rcm_lifecycle DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    CONSTANTS:

      gc_not_started TYPE zteinv_rcm_req-req_status
        VALUE 'NOT_STARTED',

      gc_processing TYPE zteinv_rcm_req-req_status
        VALUE 'PROCESSING',

      gc_success TYPE zteinv_rcm_req-req_status
        VALUE 'SUCCESS',

      gc_rejected TYPE zteinv_rcm_req-req_status
        VALUE 'REJECTED',

      gc_unknown TYPE zteinv_rcm_req-req_status
        VALUE 'UNKNOWN'.


    TYPES:

      BEGIN OF ty_result,

        accepted                TYPE abap_bool,
        status                  TYPE zteinv_rcm_req-req_status,
        attempt_count           TYPE i,
        reconciliation_required TYPE abap_bool,
        message                 TYPE string,

        mapping TYPE
          zcl_einv_rcm_result_map=>ty_mapping,

      END OF ty_result.


    METHODS start_simulation

      IMPORTING
        is_request TYPE zi_einv_rcm_req

      RETURNING
        VALUE(rs_result) TYPE ty_result.


    METHODS complete_simulation

      IMPORTING
        im_http_code TYPE i
        im_response  TYPE string

      RETURNING
        VALUE(rs_result) TYPE ty_result.


    METHODS get_state

      RETURNING
        VALUE(rs_result) TYPE ty_result.


  PRIVATE SECTION.

    DATA:

      ms_request TYPE zi_einv_rcm_req,

      mv_status TYPE zteinv_rcm_req-req_status
        VALUE 'NOT_STARTED',

      mv_attempt_count TYPE i.


ENDCLASS.



CLASS ZCL_EINV_RCM_LIFECYCLE IMPLEMENTATION.


  METHOD get_state.

    rs_result-status = mv_status.

    rs_result-attempt_count = mv_attempt_count.

    rs_result-reconciliation_required =
      xsdbool( mv_status = gc_unknown ).

  ENDMETHOD.


  METHOD start_simulation.


    rs_result = get_state( ).


    "==================================================
    " STEP 01 - Prevent repeated processing
    "==================================================

    IF mv_status <> gc_not_started.

      rs_result-message =
        |Processing cannot start from { mv_status }.|.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 02 - Simulation safety validation
    "==================================================

    IF is_request-ProcessingMode <> 'T'

       OR is_request-RequestStatus <> 'SIMULATED'

       OR is_request-AttemptCount <> 0.


      rs_result-message =
        'Only simulation requests are permitted.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 03 - Restrict to verified test document
    "==================================================

    IF is_request-CompanyCode <> '1000'

       OR is_request-AccountingDocument <>
          '5100000040'

       OR is_request-FiscalYear <> '2026'

       OR is_request-DocumentType <> 'RE'.


      rs_result-message =
        'Document is not permitted for simulation.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 04 - Validate mandatory request information
    "==================================================

    IF is_request-BusinessPlace IS INITIAL

       OR is_request-SelfInvoiceNumber IS INITIAL

       OR is_request-SelfInvoiceDate IS INITIAL

       OR strlen(
            is_request-RecipientGSTIN ) <> 15.


      rs_result-message =
        'Processing request contains incomplete data.'.

      RETURN.

    ENDIF.


    "==================================================
    " STEP 05 - Preserve original simulation request
    "
    " The reusable mapper requires:
    " Mode T / Status SIMULATED / Attempt Count 0
    "==================================================

    ms_request = is_request.


    "==================================================
    " STEP 06 - Start in-memory processing
    "==================================================

    mv_status = gc_processing.

    mv_attempt_count = mv_attempt_count + 1.


    rs_result = get_state( ).

    rs_result-accepted = abap_true.

    rs_result-message =
      'Simulation processing started.'.


  ENDMETHOD.


  METHOD complete_simulation.


    rs_result = get_state( ).


    "==================================================
    " STEP 01 - Validate current processing state
    "==================================================

    IF mv_status <> gc_processing.


      rs_result-message =
        |Response not permitted in state { mv_status }.|.

      RETURN.


    ENDIF.


    "==================================================
    " STEP 02 - Default to safe UNKNOWN state
    "
    " Unexpected processing errors must not allow
    " another automatic generation attempt.
    "==================================================

    mv_status = gc_unknown.


    TRY.


        "==============================================
        " STEP 03 - Reuse validated result mapping
        "==============================================

        DATA(ls_mapping) =

          zcl_einv_rcm_result_map=>map_mock_response(

            is_request = ms_request

            im_http_code = im_http_code

            im_response = im_response

          ).


        "==============================================
        " STEP 04 - Validate mapping result
        "==============================================

        IF ls_mapping-valid <> abap_true

           OR ls_mapping-has_log <> abap_true.


          rs_result = get_state( ).

          rs_result-accepted = abap_true.

          rs_result-message =
            |Mapping failed: { ls_mapping-message }|.

          RETURN.


        ENDIF.


        "==============================================
        " STEP 05 - Determine final lifecycle status
        "==============================================

        CASE ls_mapping-outcome.


          WHEN zcl_einv_rcm_response=>gc_success.


            IF ls_mapping-has_irn = abap_true

               AND ls_mapping-irn_row
                   IS NOT INITIAL.


              mv_status = gc_success.


            ENDIF.



          WHEN zcl_einv_rcm_response=>gc_error.


            IF ls_mapping-has_irn = abap_false

               AND ls_mapping-irn_row IS INITIAL.


              mv_status = gc_rejected.


            ENDIF.



          WHEN zcl_einv_rcm_response=>gc_unknown.


            mv_status = gc_unknown.



          WHEN OTHERS.


            mv_status = gc_unknown.


        ENDCASE.


        "==============================================
        " STEP 06 - Verify result consistency
        "==============================================

        IF ( ls_mapping-outcome = 'S'
             AND mv_status <> gc_success )

           OR ( ls_mapping-outcome = 'E'
                AND mv_status <> gc_rejected )

           OR ( ls_mapping-outcome = 'U'
                AND ( ls_mapping-has_irn = abap_true
                      OR ls_mapping-irn_row
                         IS NOT INITIAL ) )

           OR ( ls_mapping-outcome <> 'S'
                AND ls_mapping-outcome <> 'E'
                AND ls_mapping-outcome <> 'U' ).


          mv_status = gc_unknown.

          rs_result = get_state( ).

          rs_result-accepted = abap_true.

          rs_result-message =
            'Inconsistent mapping. Reconciliation required.'.

          RETURN.


        ENDIF.


        "==============================================
        " STEP 07 - Return final processing result
        "==============================================

        rs_result = get_state( ).

        rs_result-accepted = abap_true.

        rs_result-message = ls_mapping-message.

        rs_result-mapping = ls_mapping.


      CATCH cx_root INTO DATA(lx_error).


        "==============================================
        " Unexpected technical exception
        "==============================================

        mv_status = gc_unknown.

        rs_result = get_state( ).

        rs_result-accepted = abap_true.

        rs_result-message =
          |Processing error: { lx_error->get_text( ) }|.


    ENDTRY.


    "==================================================
    " IN-MEMORY PROCESSING ONLY
    "
    " NO DATABASE INSERT
    " NO DATABASE UPDATE
    " NO COMMIT
    " NO HTTP EXECUTION
    "==================================================


  ENDMETHOD.
ENDCLASS.
