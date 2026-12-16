CLASS zcl_http_einv_rcm_poc DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_http_service_extension.

  PROTECTED SECTION.
  PRIVATE SECTION.

ENDCLASS.



CLASS ZCL_HTTP_EINV_RCM_POC IMPLEMENTATION.


  METHOD if_http_service_extension~handle_request.

    TRY.

        "==============================================
        " STEP 01 - CSRF protection
        "==============================================

        DATA(lv_valid) =
          cl_http_service_utility=>handle_csrf(
            EXPORTING
              request  = request
              response = response
          ).

        IF lv_valid <> abap_true.
          RETURN.
        ENDIF.

        IF to_lower(
             request->get_header_field(
               i_name = 'X-CSRF-Token'
             )
           ) = 'fetch'.

          RETURN.

        ENDIF.

        "==============================================
        " STEP 02 - Allow POST only
        "==============================================

        response->set_header_field(
          i_name  = 'Content-Type'
          i_value = 'application/json'
        ).

        response->set_header_field(
          i_name  = 'Cache-Control'
          i_value = 'no-store'
        ).

        IF request->get_method( ) <> 'POST'.

          response->set_status(
            i_code   = 405
            i_reason = 'Method Not Allowed'
          ).

          response->set_header_field(
            i_name  = 'Allow'
            i_value = 'POST'
          ).

          response->set_text(
            `{"status":"METHOD_NOT_ALLOWED"}`
          ).

          RETURN.

        ENDIF.

        "==============================================
        " STEP 03 - Mandatory safety restrictions
        "
        " Both productive switches must be disabled.
        " Access through public read-only methods.
        "==============================================

        IF zcl_einv_rcm_request=>is_productive_enabled( )
             <> abap_false

           OR zcl_einv_rcm=>is_live_irn_enabled( )
             <> abap_false.

          response->set_status(
            i_code   = 403
            i_reason = 'Forbidden'
          ).

          response->set_text(
            `{"status":"BLOCKED",` &&
            `"message":"Productive switches must be disabled."}`
          ).

          RETURN.

        ENDIF.

        "==============================================
        " STEP 04 - Verify existing worker safety guard
        "
        " Fixed synthetic document identity only.
        " No document parameters accepted from UI.
        "==============================================

        DATA(ls_worker) =
          zcl_einv_rcm_result_tx=>run_productive(
            im_bukrs = 'TST0'
            im_docno = '9999999999'
            im_year  = '2099'
            im_type  = 'RE'
          ).

        IF ls_worker-request_status <> 'BLOCKED'
           OR ls_worker-claim_committed = abap_true
           OR ls_worker-post_attempted = abap_true
           OR ls_worker-result_committed = abap_true.

          response->set_status(
            i_code   = 500
            i_reason = 'Safety Check Failed'
          ).

          response->set_text(
            `{"status":"SAFETY_CHECK_FAILED"}`
          ).

          RETURN.

        ENDIF.

        "==============================================
        " STEP 05 - First empty RAP transaction boundary
        "
        " No EML modification has been performed.
        "==============================================

        COMMIT ENTITIES.

        DATA(lv_commit_1) = sy-subrc.

        IF lv_commit_1 <> 0.

          ROLLBACK ENTITIES.

          response->set_status(
            i_code   = 500
            i_reason = 'Commit Check Failed'
          ).

          response->set_text(
            `{"status":"FIRST_COMMIT_FAILED"}`
          ).

          RETURN.

        ENDIF.

        "==============================================
        " STEP 06 - Second empty transaction boundary
        "==============================================

        COMMIT ENTITIES.

        DATA(lv_commit_2) = sy-subrc.

        IF lv_commit_2 <> 0.

          ROLLBACK ENTITIES.

          response->set_status(
            i_code   = 500
            i_reason = 'Commit Check Failed'
          ).

          response->set_text(
            `{"status":"SECOND_COMMIT_FAILED"}`
          ).

          RETURN.

        ENDIF.

        "==============================================
        " STEP 07 - Return technical POC result
        "==============================================

        response->set_status(
          i_code   = 200
          i_reason = 'OK'
        ).

        response->set_text(
          `{"status":"SUCCESS",` &&
          `"worker_status":"BLOCKED",` &&
          `"productive_enabled":false,` &&
          `"live_irn_enabled":false,` &&
          `"commit_1":0,` &&
          `"commit_2":0,` &&
          `"claim_committed":false,` &&
          `"post_attempted":false,` &&
          `"result_committed":false}`
        ).

      CATCH cx_root.

        "Do not disclose internal exception details.

        TRY.

            response->set_status(
              i_code   = 500
              i_reason = 'Internal Server Error'
            ).

            response->set_text(
              `{"status":"TECHNICAL_ERROR"}`
            ).

          CATCH cx_root.
            RETURN.

        ENDTRY.

    ENDTRY.

  ENDMETHOD.
ENDCLASS.
