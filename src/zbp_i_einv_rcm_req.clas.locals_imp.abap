
CLASS lhc_rcmrequest DEFINITION
  INHERITING FROM cl_abap_behavior_handler.

  PRIVATE SECTION.

    METHODS validatesimulation
      FOR VALIDATE ON SAVE
      IMPORTING keys
                  FOR rcmrequest~validatesimulation.

    METHODS validatepayloadpair
      FOR VALIDATE ON SAVE
      IMPORTING keys
                  FOR rcmrequest~validatepayloadpair.

    METHODS validatepayloadorigin
      FOR VALIDATE ON SAVE
      IMPORTING keys FOR requestpayload~validatepayloadorigin.

    METHODS runsimulation
      FOR MODIFY
      IMPORTING keys
                  FOR ACTION rcmrequest~runsimulation.

    METHODS claimforsubmission
      FOR MODIFY
      IMPORTING keys
                  FOR ACTION rcmrequest~claimforsubmission.

    METHODS completesubmission
      FOR MODIFY
      IMPORTING keys
                  FOR ACTION rcmrequest~completesubmission.

    METHODS precheck_create
      FOR PRECHECK
      IMPORTING entities FOR CREATE rcmrequest.

ENDCLASS.


CLASS lsc_zi_einv_rcm_req DEFINITION
  INHERITING FROM cl_abap_behavior_saver_failed.

  PROTECTED SECTION.

    METHODS save_modified REDEFINITION.
    METHODS cleanup REDEFINITION.
    METHODS cleanup_finalize REDEFINITION.

ENDCLASS.


CLASS lhc_rcmrequest IMPLEMENTATION.

  METHOD validatesimulation.

    DATA:
      ls_request TYPE zi_einv_rcm_req,
      lv_allowed TYPE abap_bool.

    READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
      ENTITY rcmrequest
      ALL FIELDS
      WITH CORRESPONDING #( keys )
      RESULT DATA(lt_requests).

    LOOP AT keys INTO DATA(ls_key).

      CLEAR:
        ls_request,
        lv_allowed.

      READ TABLE lt_requests
        WITH KEY %tky = ls_key-%tky
        INTO DATA(ls_row).

      IF sy-subrc = 0.

        ls_request = CORRESPONDING #( ls_row ).

        "----------------------------------------------
        " STEP 01 - Initial simulation request
        "----------------------------------------------
        IF ls_request-processingmode = 'T'
           AND ls_request-requeststatus = 'SIMULATED'
           AND ls_request-attemptcount = 0.

          lv_allowed = abap_true.

          "----------------------------------------------
          " STEP 02 - Completed simulation request
          "----------------------------------------------
        ELSEIF ls_request-processingmode = 'T'
           AND ls_request-attemptcount = 1
           AND ( ls_request-requeststatus = 'SIM_SUCCESS'
              OR ls_request-requeststatus = 'SIM_REJECTED'
              OR ls_request-requeststatus = 'SIM_UNKNOWN' ).

          READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
            ENTITY rcmrequest BY \_payload
            FIELDS ( jsonpayload )
            WITH VALUE #(
              ( %tky = ls_key-%tky )
            )
            RESULT DATA(lt_sim_payload)
            FAILED DATA(ls_sim_failed).

          IF ls_sim_failed IS INITIAL
             AND lines( lt_sim_payload ) = 1.

            lv_allowed =
              zcl_einv_rcm_result_tx=>is_completion_allowed(
                is_request = ls_request
                iv_json    = lt_sim_payload[ 1 ]-jsonpayload
              ).

          ENDIF.

          "----------------------------------------------
          " STEP 03 - Controlled productive request
          "----------------------------------------------

        ELSEIF ls_request-processingmode = 'P'

           AND zcl_einv_rcm_result_tx=>is_rap_transition_enabled(
                 is_request = ls_request
               ) = abap_true.


          READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
            ENTITY rcmrequest BY \_payload
            FIELDS ( jsonpayload )
            WITH VALUE #(
              ( %tky = ls_key-%tky )
            )
            RESULT DATA(lt_prod_payload)
            FAILED DATA(ls_prod_failed).

          IF ls_prod_failed IS INITIAL
             AND lines( lt_prod_payload ) = 1.

            CASE ls_request-requeststatus.

              WHEN 'QUEUED'.

                lv_allowed =
  zcl_einv_rcm_request=>is_productive_state_allowed(
    is_request         = ls_request
    iv_json            = lt_prod_payload[ 1 ]-jsonpayload
    iv_save_validation = abap_true
  ).

              WHEN 'PROCESSING'.

                IF zcl_einv_rcm_result_tx=>is_claim_save_owner(
                     is_request = ls_request
                   ) = abap_true.

                  lv_allowed =
  zcl_einv_rcm_request=>is_productive_state_allowed(
    is_request         = ls_request
    iv_json            = lt_prod_payload[ 1 ]-jsonpayload
    iv_save_validation = abap_true
  ).

                ENDIF.

              WHEN 'SUCCESS'
                OR 'REJECTED'
                OR 'UNKNOWN'
                OR 'PREP_ERROR'.

                lv_allowed =
                  zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
                    is_request = ls_request
                    iv_json    = lt_prod_payload[ 1 ]-jsonpayload
                  ).

              WHEN OTHERS.

                lv_allowed = abap_false.

            ENDCASE.

          ENDIF.

        ENDIF.

      ENDIF.

      "------------------------------------------------
      " STEP 04 - Reject unauthorized request states
      "------------------------------------------------
      IF lv_allowed <> abap_true.

        APPEND VALUE #(
          %tky = ls_key-%tky
        ) TO failed-rcmrequest.

        APPEND VALUE #(
          %tky                    = ls_key-%tky
          %element-processingmode = if_abap_behv=>mk-on
          %element-requeststatus  = if_abap_behv=>mk-on
          %element-attemptcount   = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text     = 'Only simulation requests are permitted.'
          )
        ) TO reported-rcmrequest.

      ENDIF.

    ENDLOOP.

  ENDMETHOD.


  METHOD validatepayloadpair.

    LOOP AT keys INTO DATA(ls_key).

      "------------------------------------------------
      " Read dependent JSON from transactional buffer
      "------------------------------------------------
      READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
        ENTITY rcmrequest BY \_payload
        FIELDS ( jsonpayload )
        WITH VALUE #(
          ( %tky = ls_key-%tky )
        )
        RESULT DATA(lt_payload)
        FAILED DATA(ls_read_failed).

      DATA(lv_error) = ``.

      IF ls_read_failed IS NOT INITIAL
         OR lines( lt_payload ) <> 1.

        lv_error = 'Request requires exactly one JSON payload.'.

      ELSEIF lt_payload[ 1 ]-jsonpayload IS INITIAL.

        lv_error = 'Request JSON payload cannot be empty.'.

      ENDIF.

      IF lv_error IS NOT INITIAL.

        APPEND VALUE #(
          %tky = ls_key-%tky
        ) TO failed-rcmrequest.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text     = lv_error
          )
        ) TO reported-rcmrequest.

      ENDIF.

    ENDLOOP.

  ENDMETHOD.

  METHOD validatepayloadorigin.

    LOOP AT keys INTO DATA(ls_key).

      DATA(lv_parent_persisted) = abap_false.

      "The managed root of a legitimate deep create
      "is still in the RAP transactional buffer.

      SELECT SINGLE @abap_true
        FROM zteinv_rcm_req
        WHERE bukrs    = @ls_key-companycode
          AND docno    = @ls_key-accountingdocument
          AND doc_year = @ls_key-fiscalyear
          AND doc_type = @ls_key-documenttype
        INTO @lv_parent_persisted.

      IF lv_parent_persisted <> abap_true.
        CONTINUE.
      ENDIF.

      APPEND VALUE #(
        %tky = ls_key-%tky
      ) TO failed-requestpayload.

      APPEND VALUE #(
        %tky = ls_key-%tky
        %element-jsonpayload = if_abap_behv=>mk-on
        %msg = new_message_with_text(
          severity = if_abap_behv_message=>severity-error
          text = 'Cannot attach JSON to a committed request.'
        )
      ) TO reported-requestpayload.

    ENDLOOP.

  ENDMETHOD.


  METHOD runsimulation.

    DATA:
      ls_request    TYPE zi_einv_rcm_req,
      ls_final      TYPE zi_einv_rcm_req,
      lv_status     TYPE zteinv_rcm_req-req_status,
      lv_message    TYPE string,
      lv_json       TYPE string,
      lv_registered TYPE abap_bool.

    LOOP AT keys INTO DATA(ls_key).

      CLEAR:
        ls_request,
        ls_final,
        lv_status,
        lv_message,
        lv_json,
        lv_registered.

      TRY.

          DO 1 TIMES.

            "------------------------------------------
            " STEP 01 - Read processing request
            "------------------------------------------
            READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
              ENTITY rcmrequest
              ALL FIELDS
              WITH VALUE #(
                ( %tky = ls_key-%tky )
              )
              RESULT DATA(lt_requests)
              FAILED DATA(ls_read_failed).

            IF ls_read_failed IS NOT INITIAL
               OR lines( lt_requests ) <> 1.

              lv_message =
                'Simulation request could not be read.'.
              EXIT.

            ENDIF.

            ls_request = CORRESPONDING #( lt_requests[ 1 ] ).

            "------------------------------------------
            " STEP 02 - Read dependent JSON payload
            "------------------------------------------
            READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
              ENTITY rcmrequest BY \_payload
              FIELDS ( jsonpayload )
              WITH VALUE #(
                ( %tky = ls_key-%tky )
              )
              RESULT DATA(lt_payload)
              FAILED DATA(ls_payload_failed).

            IF ls_payload_failed IS NOT INITIAL
               OR lines( lt_payload ) <> 1.

              lv_message =
                'Request requires exactly one JSON payload.'.
              EXIT.

            ENDIF.

            lv_json = lt_payload[ 1 ]-jsonpayload.

            IF lv_json IS INITIAL.

              lv_message = 'Request JSON payload is empty.'.
              EXIT.

            ENDIF.

            "------------------------------------------
            " STEP 03 - Start simulation lifecycle
            "------------------------------------------
            DATA(lo_lifecycle) =
              NEW zcl_einv_rcm_lifecycle( ).

            DATA(ls_started) =
              lo_lifecycle->start_simulation(
                is_request = ls_request
              ).

            IF ls_started-accepted <> abap_true.

              lv_message = ls_started-message.

              IF lv_message IS INITIAL.

                lv_message =
                  'Simulation could not be started.'.

              ENDIF.

              EXIT.

            ENDIF.

            "------------------------------------------
            " STEP 04 - Process mock response
            " No actual HTTP execution
            "------------------------------------------
            DATA(ls_completed) =
              lo_lifecycle->complete_simulation(
                im_http_code = ls_key-%param-httpcode
                im_response  = ls_key-%param-responsebody
              ).

            IF ls_completed-accepted <> abap_true
               OR ls_completed-mapping-valid <> abap_true.

              lv_message = ls_completed-message.

              IF lv_message IS INITIAL.

                lv_message =
                  'Simulation result mapping is incomplete.'.

              ENDIF.

              EXIT.

            ENDIF.

            "------------------------------------------
            " STEP 05 - Determine final simulation state
            "------------------------------------------
            CASE ls_completed-status.

              WHEN 'SUCCESS'.
                lv_status = 'SIM_SUCCESS'.

              WHEN 'REJECTED'.
                lv_status = 'SIM_REJECTED'.

              WHEN 'UNKNOWN'.
                lv_status = 'SIM_UNKNOWN'.

              WHEN OTHERS.

                lv_message =
                  'Unexpected simulation completion state.'.
                EXIT.

            ENDCASE.

            "------------------------------------------
            " STEP 06 - Update RAP transactional buffer
            "------------------------------------------
            MODIFY ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
              ENTITY rcmrequest
              UPDATE FIELDS (
                requeststatus
                attemptcount
                changeddate
                changedtime
              )
              WITH VALUE #(
                (
                  %tky          = ls_key-%tky
                  requeststatus = lv_status
                  attemptcount  = 1
                  changeddate   =
                    cl_abap_context_info=>get_system_date( )
                  changedtime   =
                    cl_abap_context_info=>get_system_time( )
                )
              )
              FAILED DATA(ls_update_failed).

            IF ls_update_failed IS NOT INITIAL.

              lv_message =
                'Simulation request update failed.'.
              EXIT.

            ENDIF.

            "------------------------------------------
            " STEP 07 - Read final request image
            "------------------------------------------
            READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
              ENTITY rcmrequest
              ALL FIELDS
              WITH VALUE #(
                ( %tky = ls_key-%tky )
              )
              RESULT DATA(lt_final)
              FAILED DATA(ls_final_failed).

            IF ls_final_failed IS NOT INITIAL
               OR lines( lt_final ) <> 1.

              lv_message =
                'Updated simulation request could not be read.'.
              EXIT.

            ENDIF.

            ls_final = CORRESPONDING #( lt_final[ 1 ] ).

            "------------------------------------------
            " STEP 08 - Register prepared result
            " Registration requires private test adapter.
            "------------------------------------------
            lv_registered =
              zcl_einv_rcm_result_tx=>remember_completion(
                is_request = ls_final
                iv_json    = lv_json
                is_mapping = ls_completed-mapping
              ).

          ENDDO.

        CATCH cx_root INTO DATA(lx_error).

          lv_message = lx_error->get_text( ).

      ENDTRY.

      "------------------------------------------------
      " STEP 09 - Report action result
      "------------------------------------------------
      IF lv_message IS NOT INITIAL.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %op-%action-runsimulation = if_abap_behv=>mk-on
        ) TO failed-rcmrequest.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %op-%action-runsimulation = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text     = lv_message
          )
        ) TO reported-rcmrequest.

      ELSE.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %op-%action-runsimulation = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-success
            text     = |Simulation: { lv_status }|
          )
        ) TO reported-rcmrequest.

      ENDIF.

    ENDLOOP.

    "No actual HTTP execution.
    "No explicit COMMIT or ROLLBACK.

  ENDMETHOD.


  METHOD claimforsubmission.

    DATA:
      ls_candidate TYPE zi_einv_rcm_req,
      lv_message   TYPE string.

    LOOP AT keys INTO DATA(ls_key).

      CLEAR:
        ls_candidate,
        lv_message.

      DO 1 TIMES.

        "==============================================
        " STEP 01 - Controlled RAP execution validation
        "==============================================
        IF zcl_einv_rcm_result_tx=>is_rap_transition_enabled(

             is_request = VALUE zi_einv_rcm_req(

               companycode        = ls_key-companycode
               accountingdocument = ls_key-accountingdocument
               fiscalyear         = ls_key-fiscalyear
               documenttype       = ls_key-documenttype
               processingmode     = 'P'

             )

           ) <> abap_true.

          lv_message = 'Productive processing is disabled.'.

          EXIT.

        ENDIF.

        "----------------------------------------------
        " STEP 02 - Read request under RAP instance lock
        "----------------------------------------------
        READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
          ENTITY rcmrequest
          ALL FIELDS
          WITH VALUE #(
            ( %tky = ls_key-%tky )
          )
          RESULT DATA(lt_requests)
          FAILED DATA(ls_read_failed).

        IF ls_read_failed IS NOT INITIAL
           OR lines( lt_requests ) <> 1.

          lv_message = 'Processing request could not be read.'.
          EXIT.

        ENDIF.

        ls_candidate = CORRESPONDING #( lt_requests[ 1 ] ).

        "----------------------------------------------
        " STEP 03 - Verify worker claim ownership
        "----------------------------------------------
        IF zcl_einv_rcm_result_tx=>authorize_claim_action(
     is_request = ls_candidate
   ) <> abap_true.

          lv_message =
            'Processing claim requires authorized worker.'.
          EXIT.

        ENDIF.

        IF ls_candidate-processingmode <> 'P'
           OR ls_candidate-requeststatus <> 'QUEUED'
           OR ls_candidate-attemptcount <> 0.

          lv_message =
            'Request is not eligible for processing claim.'.
          EXIT.

        ENDIF.

        "----------------------------------------------
        " STEP 04 - Read original dependent payload
        "----------------------------------------------
        READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
          ENTITY rcmrequest BY \_payload
          FIELDS ( jsonpayload )
          WITH VALUE #(
            ( %tky = ls_key-%tky )
          )
          RESULT DATA(lt_payload)
          FAILED DATA(ls_payload_failed).

        IF ls_payload_failed IS NOT INITIAL
           OR lines( lt_payload ) <> 1.

          lv_message =
            'Request payload is missing or invalid.'.
          EXIT.

        ENDIF.

        "----------------------------------------------
        " STEP 05 - Prepare candidate transition
        "----------------------------------------------
        ls_candidate-requeststatus = 'PROCESSING'.
        ls_candidate-attemptcount  = 1.

        ls_candidate-changeddate =
          cl_abap_context_info=>get_system_date( ).

        ls_candidate-changedtime =
          cl_abap_context_info=>get_system_time( ).

        "----------------------------------------------
        " STEP 06 - Validate state transition
        "----------------------------------------------
        IF zcl_einv_rcm_request=>is_productive_state_allowed(
             is_request = ls_candidate
             iv_json    = lt_payload[ 1 ]-jsonpayload
           ) <> abap_true.

          lv_message = 'Productive state transition rejected.'.
          EXIT.

        ENDIF.

        "----------------------------------------------
        " STEP 07 - Register claim in RAP buffer
        "----------------------------------------------
        MODIFY ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
          ENTITY rcmrequest
          UPDATE FIELDS (
            requeststatus
            attemptcount
            changeddate
            changedtime
          )
          WITH VALUE #(
            (
              %tky          = ls_key-%tky
              requeststatus = ls_candidate-requeststatus
              attemptcount  = ls_candidate-attemptcount
              changeddate   = ls_candidate-changeddate
              changedtime   = ls_candidate-changedtime
            )
          )
          FAILED DATA(ls_update_failed).

        IF ls_update_failed IS NOT INITIAL.

          lv_message = 'Processing claim could not be registered.'.
          EXIT.

        ENDIF.

      ENDDO.

      "------------------------------------------------
      " STEP 08 - Report claim result
      "------------------------------------------------
      IF lv_message IS NOT INITIAL.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-claimforsubmission = if_abap_behv=>mk-on
        ) TO failed-rcmrequest.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %op-%action-claimforsubmission = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text     = lv_message
          )
        ) TO reported-rcmrequest.

      ELSE.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %op-%action-claimforsubmission = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-success
            text     = 'Processing claim staged.'
          )
        ) TO reported-rcmrequest.

      ENDIF.

    ENDLOOP.

    "No HTTP execution.
    "No explicit COMMIT or ROLLBACK.

  ENDMETHOD.


  METHOD completesubmission.

    DATA:
      ls_current TYPE zi_einv_rcm_req,
      ls_target  TYPE zi_einv_rcm_req,
      lv_message TYPE string.

    LOOP AT keys INTO DATA(ls_key).

      CLEAR:
        ls_current,
        ls_target,
        lv_message.

      TRY.

          DO 1 TIMES.

            "------------------------------------------
            " STEP 01 - Read current productive request
            "------------------------------------------
            READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
              ENTITY rcmrequest
              ALL FIELDS
              WITH VALUE #(
                ( %tky = ls_key-%tky )
              )
              RESULT DATA(lt_requests)
              FAILED DATA(ls_read_failed).

            IF ls_read_failed IS NOT INITIAL
               OR lines( lt_requests ) <> 1.

              lv_message =
                'Processing request could not be read.'.
              EXIT.

            ENDIF.

            ls_current = CORRESPONDING #( lt_requests[ 1 ] ).

            "------------------------------------------
            " STEP 02 - Obtain prepared worker result
            "------------------------------------------
            ls_target =
              zcl_einv_rcm_result_tx=>get_prod_target(
                is_request = ls_current
              ).

            IF ls_target IS INITIAL.

              lv_message =
                'Prepared worker result not available.'.
              EXIT.

            ENDIF.

            "------------------------------------------
            " STEP 03 - Read original JSON payload
            "------------------------------------------
            READ ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
              ENTITY rcmrequest BY \_payload
              FIELDS ( jsonpayload )
              WITH VALUE #(
                ( %tky = ls_key-%tky )
              )
              RESULT DATA(lt_payload)
              FAILED DATA(ls_payload_failed).

            IF ls_payload_failed IS NOT INITIAL
               OR lines( lt_payload ) <> 1.

              lv_message = 'Processing payload not available.'.
              EXIT.

            ENDIF.

            "------------------------------------------
            " STEP 04 - Validate productive completion
            "------------------------------------------
            IF zcl_einv_rcm_result_tx=>is_prod_completion_allowed(
                 is_request = ls_target
                 iv_json    = lt_payload[ 1 ]-jsonpayload
               ) <> abap_true.

              lv_message = 'Productive completion rejected.'.
              EXIT.

            ENDIF.

            "------------------------------------------
            " STEP 05 - Update final request state
            "------------------------------------------
            MODIFY ENTITIES OF zi_einv_rcm_req IN LOCAL MODE
              ENTITY rcmrequest
              UPDATE FIELDS (
                requeststatus
                changeddate
                changedtime
              )
              WITH VALUE #(
                (
                  %tky          = ls_key-%tky
                  requeststatus = ls_target-requeststatus
                  changeddate   = ls_target-changeddate
                  changedtime   = ls_target-changedtime
                )
              )
              FAILED DATA(ls_update_failed).

            IF ls_update_failed IS NOT INITIAL.

              lv_message = 'Final request update failed.'.
              EXIT.

            ENDIF.

          ENDDO.

        CATCH cx_root INTO DATA(lx_error).

          lv_message = lx_error->get_text( ).

      ENDTRY.

      "------------------------------------------------
      " STEP 06 - Report completion result
      "------------------------------------------------
      IF lv_message IS NOT INITIAL.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %fail-cause = if_abap_behv=>cause-unspecific
          %op-%action-completesubmission = if_abap_behv=>mk-on
        ) TO failed-rcmrequest.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %op-%action-completesubmission = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text     = lv_message
          )
        ) TO reported-rcmrequest.

      ELSE.

        APPEND VALUE #(
          %tky = ls_key-%tky
          %op-%action-completesubmission = if_abap_behv=>mk-on
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-success
            text     = 'Processing completion staged.'
          )
        ) TO reported-rcmrequest.

      ENDIF.

    ENDLOOP.

    "No HTTP execution.
    "No explicit COMMIT or ROLLBACK.

  ENDMETHOD.

  METHOD precheck_create.

    LOOP AT entities INTO DATA(ls_entity).

      CHECK ls_entity-processingmode = 'P'.

      SELECT SINGLE billingdocument
        FROM zi_billing_inv_rcm
        WHERE companycode        = @ls_entity-companycode
          AND billingdocument    = @ls_entity-accountingdocument
          AND fiscalyear         = @ls_entity-fiscalyear
          AND billingdocumenttype = @ls_entity-documenttype
          AND businessplace      = @ls_entity-businessplace
        INTO @DATA(lv_document).

      IF sy-subrc <> 0.

        APPEND VALUE #(
          %cid = ls_entity-%cid
          %fail-cause = if_abap_behv=>cause-unspecific
        ) TO failed-rcmrequest.

        APPEND VALUE #(
          %cid = ls_entity-%cid
          %msg = new_message_with_text(
            severity = if_abap_behv_message=>severity-error
            text = 'RCM document not found or not authorized.'
          )
        ) TO reported-rcmrequest.

      ENDIF.

    ENDLOOP.

  ENDMETHOD.

ENDCLASS.


CLASS lsc_zi_einv_rcm_req IMPLEMENTATION.

  METHOD save_modified.

    DATA:
      lt_requests TYPE SORTED TABLE OF zi_einv_rcm_req
        WITH UNIQUE KEY
          companycode
          accountingdocument
          fiscalyear
          documenttype,
      ls_request  TYPE zi_einv_rcm_req.

    "--------------------------------------------------
    " STEP 01 - Collect newly created requests
    "--------------------------------------------------
    LOOP AT create-rcmrequest INTO DATA(ls_create).

      ls_request = CORRESPONDING #( ls_create ).

      INSERT ls_request INTO TABLE lt_requests.

    ENDLOOP.

    "--------------------------------------------------
    " STEP 02 - Collect updated requests
    "--------------------------------------------------
    LOOP AT update-rcmrequest INTO DATA(ls_update).

      ls_request = CORRESPONDING #( ls_update ).

      MODIFY TABLE lt_requests FROM ls_request.

      IF sy-subrc <> 0.

        INSERT ls_request INTO TABLE lt_requests.

      ENDIF.

    ENDLOOP.

    "--------------------------------------------------
    " STEP 03 - Dispatch each request once
    "--------------------------------------------------
    LOOP AT lt_requests INTO ls_request.

      IF ls_request-processingmode = 'T'.

        "Existing simulation persistence
        zcl_einv_rcm_result_tx=>on_rap_save(
          is_request = ls_request
        ).

      ELSEIF ls_request-processingmode = 'P'.

        CASE ls_request-requeststatus.

          WHEN 'SUCCESS'
            OR 'REJECTED'
            OR 'UNKNOWN'
            OR 'PREP_ERROR'.

            "Save prepared productive result
            DATA(ls_result) =
              zcl_einv_rcm_result_tx=>save_prod_result(
                is_request = ls_request
              ).

            DATA(lv_irn_expected) =
              xsdbool(
                ls_request-requeststatus = 'SUCCESS'
              ).

            IF ls_result-success <> abap_true
               OR ls_result-log_written <> abap_true
               OR ls_result-rollback_required = abap_true
               OR ls_result-irn_written <> lv_irn_expected.

              APPEND VALUE #(
                companycode        = ls_request-companycode
                accountingdocument = ls_request-accountingdocument
                fiscalyear         = ls_request-fiscalyear
                documenttype       = ls_request-documenttype
                %fail-cause        = if_abap_behv=>cause-unspecific
              ) TO failed-rcmrequest.

              APPEND VALUE #(
                companycode        = ls_request-companycode
                accountingdocument = ls_request-accountingdocument
                fiscalyear         = ls_request-fiscalyear
                documenttype       = ls_request-documenttype
                %msg = new_message_with_text(
                  severity = if_abap_behv_message=>severity-error
                  text     = 'Productive result persistence failed.'
                )
              ) TO reported-rcmrequest.

              RETURN.

            ENDIF.

          WHEN 'QUEUED'
            OR 'PROCESSING'.

            "Managed request persistence only.
            "No additional IRN or log insertion.

        ENDCASE.

      ENDIF.

    ENDLOOP.

    "No HTTP execution.
    "No explicit COMMIT or ROLLBACK.

  ENDMETHOD.


  METHOD cleanup.

    "Clear prepared simulation transaction results
    zcl_einv_rcm_result_tx=>clear_completions( ).

    "Clear RAP transaction-specific execution contexts
    zcl_einv_rcm_result_tx=>clear_rap_claim_context( ).
    zcl_einv_rcm_result_tx=>clear_rap_dispatch_context( ).

  ENDMETHOD.


  METHOD cleanup_finalize.

    zcl_einv_rcm_result_tx=>clear_rap_claim_context( ).
    zcl_einv_rcm_result_tx=>clear_rap_dispatch_context( ).

  ENDMETHOD.

ENDCLASS.

