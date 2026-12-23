CLASS zcl_einv_rcm_cancel DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE
  GLOBAL FRIENDS zcl_einv_rcm_cancel_tx.
  PUBLIC SECTION.
    "==================================================
    " Cancellation payload preparation result
    "==================================================
    TYPES:
      BEGIN OF ty_payload_result,
        success      TYPE abap_bool,
        json_payload TYPE string,
        message      TYPE string,
      END OF ty_payload_result.
    "==================================================
    " Read-only safety switch
    "==================================================
    CLASS-METHODS is_live_cancel_enabled
      RETURNING
        VALUE(rv_enabled) TYPE abap_bool.
    "==================================================
    " Build cancellation JSON
    "
    " Pure method:
    " No database changes
    " No HTTP execution
    "==================================================
    CLASS-METHODS build_payload
      IMPORTING
        im_irn           TYPE string
        im_reason        TYPE string
        im_remarks       TYPE string
      RETURNING
        VALUE(rs_result) TYPE ty_payload_result.
  PROTECTED SECTION.
  PRIVATE SECTION.
    "==================================================
    " Productive cancellation safety switch
    "
    " DO NOT ENABLE until cancellation transaction
    " processing and integration testing are completed.
    "==================================================
    CONSTANTS gc_live_cancel_enabled
      TYPE abap_bool VALUE abap_true.

    "Temporary sandbox response capture control
    CONSTANTS gc_sandbox_capture_enabled
      TYPE abap_bool VALUE abap_false.

    "No default interpretation of provider AckDt.
    CONSTANTS gc_provider_ack_zone TYPE c LENGTH 3 VALUE 'IST'.
    CONSTANTS gc_provider_cancel_zone TYPE c LENGTH 3 VALUE 'IST'.
    "Maximum provider response clock-skew tolerance in seconds
    CONSTANTS gc_cancel_clock_skew
      TYPE i VALUE 60.

    CLASS-METHODS get_live_blocker
      IMPORTING
                im_bukrs          TYPE bukrs
                im_docno          TYPE zei_j_1ig_docno
                im_year           TYPE gjahr
                im_type           TYPE zei_invrefnum-doc_type
                iv_rap            TYPE abap_bool DEFAULT abap_false
                iv_recovery       TYPE abap_bool DEFAULT abap_false
      RETURNING VALUE(rv_message) TYPE string.

    CLASS-METHODS is_authoritative_date_valid
      IMPORTING
                im_ack_date     TYPE string
                im_cancel_date  TYPE string
      RETURNING VALUE(rv_valid) TYPE abap_bool.

    CLASS-METHODS check_live_window
      IMPORTING im_ack_date      TYPE string
      RETURNING VALUE(rs_result) TYPE zcl_einv_rcm_cancel_check=>ty_result.
    "==================================================
    " Existing FI cancellation configuration
    "
    " Verify technical scenario/service combination
    " before enabling productive execution.
    "==================================================
    CONSTANTS:
      gc_comm_scenario TYPE c LENGTH 30
        VALUE 'ZCOMM_TO_CANCEL_IRN',
      gc_service_id    TYPE c LENGTH 30
        VALUE 'ZEXPTAX_CANCELIRN_REST'.
    "==================================================
    " Prepared cancellation request
    "==================================================
    TYPES:
      BEGIN OF ty_prepared,
        success      TYPE abap_bool,
        message      TYPE string,
        gstin        TYPE string,
        irn          TYPE string,
        ack_date     TYPE string,
        json_payload TYPE string,
      END OF ty_prepared.
    "==================================================
    " Prepare cancellation from persisted RCM data
    "==================================================
    CLASS-METHODS prepare_cancel
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
        im_reason        TYPE string
        im_remarks       TYPE string
        iv_rap           TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rs_result) TYPE ty_prepared.
    "==================================================
    " Private cancellation HTTP adapter
    "
    " Only the cancellation transaction worker may call this
    " adapter with a committed claim. Local tests can verify blocking.
    "==================================================
    CLASS-METHODS submit_http
      IMPORTING
        im_bukrs         TYPE bukrs
        im_docno         TYPE zei_j_1ig_docno
        im_year          TYPE gjahr
        im_type          TYPE zei_invrefnum-doc_type
        im_reason        TYPE string
        im_remarks       TYPE string
        is_claim         TYPE zteinv_rcm_can OPTIONAL
        iv_expected_json TYPE string OPTIONAL
        iv_rap           TYPE abap_bool DEFAULT abap_false
        iv_recovery      TYPE abap_bool DEFAULT abap_false
      RETURNING
        VALUE(rs_result) TYPE
          zcl_einv_rcm=>ty_http_result.

    CLASS-METHODS validate_original_invoice
      IMPORTING
        is_request           TYPE zteinv_rcm_req
        iv_json              TYPE string
        iv_expected_doc_type TYPE string OPTIONAL
      RETURNING
        VALUE(rv_error)      TYPE string.

ENDCLASS.



CLASS zcl_einv_rcm_cancel IMPLEMENTATION.


  METHOD is_live_cancel_enabled.

    rv_enabled = xsdbool(
      gc_live_cancel_enabled = abap_true
      AND zcl_einv_rcm_request=>is_productive_enabled( )
            = abap_true
    ).

  ENDMETHOD.


  METHOD build_payload.
    CLEAR rs_result.
    "==================================================
    " STEP 01 - Validate IRN
    "==================================================
    IF strlen( im_irn ) <> 64
       OR im_irn CN '0123456789abcdefABCDEF'.
      rs_result-message =
        'Invalid Invoice Reference Number.'.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 02 - Validate cancellation reason
    "==================================================
    IF im_reason <> '1'
       AND im_reason <> '2'
       AND im_reason <> '3'
       AND im_reason <> '4'.
      rs_result-message =
        'Invalid cancellation reason.'.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 03 - Validate cancellation remarks
    "==================================================
    DATA(lv_remarks) = im_remarks.
    CONDENSE lv_remarks.
    IF lv_remarks IS INITIAL.
      rs_result-message =
        'Cancellation remarks are mandatory.'.
      RETURN.
    ENDIF.
    IF strlen( im_remarks ) > 100.
      rs_result-message =
        'Cancellation remarks exceed 100 characters.'.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 04 - Escape JSON special characters
    "==================================================
    DATA(lv_escaped_remarks) =
      escape(
        val    = im_remarks
        format = cl_abap_format=>e_json_string
      ).
    "==================================================
    " STEP 05 - Generate ExpoundTax cancellation JSON
    "
    " Retain exact field names used by existing FI API.
    "==================================================
    rs_result-json_payload =
        `{"irn":"`    && im_irn
      && `","CnlRsn":"` && im_reason
      && `","CnlRem":"` && lv_escaped_remarks
      && `"}`.
    rs_result-success = abap_true.
    rs_result-message =
      'Cancellation JSON generated successfully.'.
  ENDMETHOD.


  METHOD prepare_cancel.
    CLEAR rs_result.
    "==================================================
    " STEP 01 - Validate complete document identity
    "==================================================
    IF im_bukrs IS INITIAL
       OR im_docno IS INITIAL
       OR im_year IS INITIAL
       OR im_type IS INITIAL.
      rs_result-message =
        'Incomplete cancellation document identity.'.
      RETURN.
    ENDIF.
    "Supported RCM accounting document types
    IF im_type <> 'RE'
       AND im_type <> 'VI'
       AND im_type <> 'RR'
       AND im_type <> 'VN'.

      rs_result-message =
        'Document type not enabled for cancellation.'.
      RETURN.

    ENDIF.
    "==================================================
    " STEP 02 - Read original RCM generation request
    "==================================================
    SELECT SINGLE *
      FROM zteinv_rcm_req
      WHERE bukrs    = @im_bukrs
        AND docno    = @im_docno
        AND doc_year = @im_year
        AND doc_type = @im_type
      INTO @DATA(ls_request).
    IF sy-subrc <> 0.
      rs_result-message =
        'Original RCM processing request not found.'.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 03 - Validate successful productive request
    "==================================================
    IF ls_request-proc_mode <> 'P'
       OR ls_request-req_status <> 'SUCCESS'
       OR ls_request-attempt_count <> 1.
      rs_result-message =
        'Only successfully generated productive IRNs '
        && 'can be cancelled.'.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 04 - Read existing IRN
    "
    " Always use complete document key.
    "=================================================="
    SELECT *
      FROM zei_invrefnum
      WHERE bukrs    = @im_bukrs
        AND docno    = @im_docno
        AND doc_year = @im_year
        AND doc_type = @im_type
      INTO TABLE @DATA(lt_irn).
    IF lines( lt_irn ) <> 1.
      rs_result-message =
        'IRN record missing or not unique.'.
      RETURN.
    ENDIF.
    DATA(ls_irn) = lt_irn[ 1 ].
    "==================================================
    " STEP 05 - Validate active IRN
    "==================================================
    IF ls_irn-irn_status <> 'ACT'.
      rs_result-message =
        'Only active IRNs can be cancelled.'.
      RETURN.
    ENDIF.
    IF ls_irn-irn IS INITIAL
       OR ls_irn-ack_no IS INITIAL
       OR ls_irn-ack_date IS INITIAL.
      rs_result-message =
        'Existing IRN information is incomplete.'.
      RETURN.
    ENDIF.
    IF ls_irn-cancel_date IS NOT INITIAL.
      rs_result-message =
        'IRN already contains cancellation information.'.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 06 - Validate original document identity
    "==================================================
    IF ls_irn-bupla IS INITIAL
       OR ls_irn-bupla    <> ls_request-bupla
       OR ls_irn-odn      <> ls_request-odn
       OR ls_irn-odn_date <> ls_request-odn_date.
      rs_result-message =
        'IRN and original RCM request identity mismatch.'.
      RETURN.
    ENDIF.
    "Validate original persisted statutory document classification
    SELECT einv_json
      FROM ztsd_einv_json
      WHERE bukrs    = @im_bukrs
        AND docno    = @im_docno
        AND doc_year = @im_year
        AND doc_type = @im_type
      INTO TABLE @DATA(lt_original_payload) UP TO 2 ROWS.

    IF lines( lt_original_payload ) <> 1.
      rs_result-message =
        'Original generation JSON is missing or not unique.'.
      RETURN.
    ENDIF.

    DATA lv_expected_doc_type TYPE string.

    IF iv_rap = abap_true.

      SELECT businessplace,
             businessplacecount,
             suppliercount,
             einvoicedocumenttype
        FROM zi_billing_inv_rcm
        WHERE companycode         = @im_bukrs
          AND billingdocument     = @im_docno
          AND fiscalyear          = @im_year
          AND billingdocumenttype = @im_type
          AND isunregistered      = @abap_true
        INTO TABLE @DATA(lt_eligible) UP TO 2 ROWS.

      IF lines( lt_eligible ) <> 1
         OR ( lt_eligible[ 1 ]-einvoicedocumenttype <> 'INV'
              AND lt_eligible[ 1 ]-einvoicedocumenttype <> 'CRN' )
         OR lt_eligible[ 1 ]-businessplace <> ls_irn-bupla
         OR lt_eligible[ 1 ]-businessplacecount <> 1
         OR lt_eligible[ 1 ]-suppliercount <> 1
         OR ls_irn-signed_inv IS INITIAL
         OR ls_irn-signed_qrcode IS INITIAL.

        rs_result-message =
          'The original IRN or RCM eligibility could not be verified.'.
        RETURN.

      ENDIF.

      lv_expected_doc_type =
        CONV string( lt_eligible[ 1 ]-einvoicedocumenttype ).

    ENDIF.

    rs_result-message = validate_original_invoice(
      is_request           = ls_request
      iv_json              = CONV string(
                               lt_original_payload[ 1 ]-einv_json )
      iv_expected_doc_type = lv_expected_doc_type ).

    IF rs_result-message IS NOT INITIAL.
      RETURN.
    ENDIF.

    IF iv_rap = abap_true.

      DATA(lo_rcm) = NEW zcl_einv_rcm( ).
      DATA lv_registration_status TYPE c LENGTH 1.

      lo_rcm->get_recipient_gstin(
        EXPORTING
          im_bukrs   = im_bukrs
          im_bupla   = ls_irn-bupla
        IMPORTING
          ev_gstin   = DATA(lv_current_gstin)
          ev_status  = lv_registration_status
          ev_message = DATA(lv_registration_message)
      ).

      IF lv_registration_status <> zcl_einv_rcm=>gc_success
         OR lv_current_gstin <> CONV string( ls_request-gstin ).

        rs_result-message =
          'The original GST registration could not be verified.'.
        RETURN.

      ENDIF.

    ENDIF.

    "==================================================
    " STEP 07 - Determine original registration GSTIN
    "
    " Use persisted GSTIN rather than current master data.
    "==================================================
    DATA(lv_gstin) = CONV string( ls_request-gstin ).
    IF strlen( lv_gstin ) <> 15.
      rs_result-message =
        'Original registration GSTIN is invalid.'.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 08 - Build cancellation JSON
    "==================================================
    DATA(ls_payload) =
      build_payload(
        im_irn     = CONV string( ls_irn-irn )
        im_reason  = im_reason
        im_remarks = im_remarks
      ).
    IF ls_payload-success <> abap_true.
      rs_result-message = ls_payload-message.
      RETURN.
    ENDIF.
    "==================================================
    " STEP 09 - Return prepared request
    "==================================================
    rs_result-success      = abap_true.
    rs_result-gstin        = lv_gstin.
    rs_result-irn          = ls_irn-irn.
    rs_result-ack_date     = CONV string( ls_irn-ack_date ).
    rs_result-json_payload = ls_payload-json_payload.
    rs_result-message =
      'Cancellation request prepared successfully.'.
  ENDMETHOD.


  METHOD get_live_blocker.
    CLEAR rv_message.

    "Controlled live cancellation scope
    IF iv_recovery = abap_true
       OR zcl_einv_rcm_request=>is_live_document_allowed(
            im_bukrs = im_bukrs
            im_docno = im_docno
            im_year  = im_year
            im_type  = im_type
          ) <> abap_true.

      rv_message =
        'Live cancellation is not permitted or recovery is disabled.'.

      RETURN.

    ENDIF.

    IF is_live_cancel_enabled( ) <> abap_true
       OR zcl_einv_rcm_request=>is_productive_enabled( ) <> abap_true
       OR zcl_einv_rcm=>is_live_irn_enabled( ) <> abap_true.
      rv_message = 'Live IRN cancellation is disabled.'.
      RETURN.
    ENDIF.

    IF im_bukrs IS INITIAL
   OR im_docno IS INITIAL
   OR im_year IS INITIAL
   OR im_bukrs = 'TST0'
   OR ( im_type <> 'RE'
        AND im_type <> 'VI'
        AND im_type <> 'RR'
        AND im_type <> 'VN' ).

      rv_message =
        'Cancellation document identity is not eligible.'.
      RETURN.

    ENDIF.

    IF gc_provider_ack_zone <> 'IST'
       AND gc_provider_ack_zone <> 'UTC'.
      rv_message = 'Provider acknowledgment timezone is unverified.'.
      RETURN.
    ENDIF.

    IF iv_rap = abap_true.

      "Sandbox response capture only.
      "Do not authorize cancellation success mapping.
      IF gc_sandbox_capture_enabled = abap_true
         AND iv_recovery = abap_false.
        RETURN.
      ENDIF.

      IF gc_provider_cancel_zone <> 'IST' AND gc_provider_cancel_zone <> 'UTC'.
        rv_message = 'Provider cancellation timezone is unverified.'.
        RETURN.
      ENDIF.
      IF zcl_einv_rcm_cancel_map=>contract_verified( iv_recovery ) <> abap_true.
        rv_message = 'Authoritative cancellation response contract is unverified.'.
        RETURN.
      ENDIF.
      RETURN.
    ENDIF.

    "Mandatory release blocker. Do not replace with an unconditional
    "success or a caller-supplied boolean. Implement and verify:
    " - Finance action/company-code authorization
    " - system/client and IRN ownership, including shared tables
    " - approved provider endpoint
    " - verified cancellation success/reconciliation response contract
    rv_message = 'Cancellation business and provider controls are pending.'.
  ENDMETHOD.


  METHOD is_authoritative_date_valid.

    rv_valid = abap_false.

    IF gc_provider_ack_zone IS INITIAL
       OR gc_provider_cancel_zone IS INITIAL.
      RETURN.
    ENDIF.

    DATA lv_now TYPE timestamp.

    TEST-SEAM cancel_response_clock.
      GET TIME STAMP FIELD lv_now.
    END-TEST-SEAM.

    "Validate original acknowledgment without tolerance
    DATA(ls_ack) = zcl_einv_rcm_cancel_check=>check_window(
      im_ack_date = im_ack_date
      im_ack_zone = CONV string( gc_provider_ack_zone )
      im_now_utc  = lv_now
    ).

    IF ls_ack-allowed <> abap_true
       AND ls_ack-error_code <> 'CANCEL_WINDOW_EXPIRED'.
      RETURN.
    ENDIF.

    "Validate authoritative provider cancellation timestamp
    DATA(ls_cancellation) =
      zcl_einv_rcm_cancel_check=>check_window(
        im_ack_date = im_cancel_date
        im_ack_zone = CONV string( gc_provider_cancel_zone )
        im_now_utc  = lv_now
      ).

    IF ls_cancellation-allowed <> abap_true.

      CASE ls_cancellation-error_code.

        WHEN 'CANCEL_WINDOW_EXPIRED'.
          "Historical cancellation timestamp remains valid
          "subject to the original statutory window.

        WHEN 'ACK_IN_FUTURE'.

          "Allow bounded provider clock skew only
          "during cancellation response validation.
          IF ls_cancellation-age_seconds < - gc_cancel_clock_skew.
            RETURN.
          ENDIF.

        WHEN OTHERS.
          RETURN.

      ENDCASE.

    ENDIF.

    "Enforce actual elapsed time between acknowledgment
    "and provider cancellation without extending 24 hours.
    DATA lv_elapsed TYPE p LENGTH 16 DECIMALS 0.

    lv_elapsed =
        ls_ack-age_seconds
      - ls_cancellation-age_seconds.

    rv_valid = xsdbool(
      lv_elapsed >= 0
      AND lv_elapsed <
          zcl_einv_rcm_cancel_check=>gc_limit_seconds
    ).

  ENDMETHOD.


  METHOD check_live_window.
    DATA lv_now TYPE timestamp.
    GET TIME STAMP FIELD lv_now.
    rs_result = zcl_einv_rcm_cancel_check=>check_window(
      im_ack_date = im_ack_date
      im_ack_zone = CONV string( gc_provider_ack_zone )
      im_now_utc  = lv_now ).
  ENDMETHOD.


  METHOD submit_http.
    DATA lo_http_client
      TYPE REF TO if_web_http_client.
    CLEAR rs_result.
    rs_result-status = 'E'.
    "==================================================
    " STEP 01 - Mandatory safety restrictions
    "
    " All switches must remain disabled during
    " development.
    "==================================================
    DATA(lv_blocker) = get_live_blocker(
      im_bukrs = im_bukrs
      im_docno = im_docno
      im_year  = im_year
      im_type  = im_type
      iv_rap = iv_rap
      iv_recovery = iv_recovery ).
    IF lv_blocker IS NOT INITIAL.
      rs_result-status = 'B'.
      rs_result-message = lv_blocker.
      RETURN.
    ENDIF.

    "The worker supplies the exact persisted claim; the caller
    "cannot use the HTTP adapter as an independent public API.
    IF is_claim IS NOT SUPPLIED OR is_claim IS INITIAL
       OR is_claim-client <> sy-mandt
       OR is_claim-bukrs <> im_bukrs
       OR is_claim-docno <> im_docno
       OR is_claim-doc_year <> im_year
       OR is_claim-doc_type <> im_type
       OR ( is_claim-req_status <> 'PROCESSING'
            AND ( iv_rap <> abap_true OR iv_recovery <> abap_true
                  OR is_claim-req_status <> 'UNKNOWN' ) )
       OR is_claim-attempt_count <> 1
       OR ( iv_recovery <> abap_true AND is_claim-post_attempted <> abap_false )
       OR CONV string( is_claim-cancel_reason ) <> im_reason
       OR CONV string( is_claim-cancel_remarks ) <> im_remarks.
      rs_result-message = 'Cancellation claim is invalid.'.
      RETURN.
    ENDIF.

    TRY.
        SELECT SINGLE * FROM zteinv_rcm_can
          WHERE bukrs    = @im_bukrs
            AND docno    = @im_docno
            AND doc_year = @im_year
            AND doc_type = @im_type
          INTO @DATA(ls_committed).
        IF sy-subrc <> 0 OR ls_committed <> is_claim.
          rs_result-message = 'Committed cancellation claim mismatch.'.
          RETURN.
        ENDIF.

        "==============================================
        " STEP 02 - Prepare cancellation request
        "==============================================
        DATA(ls_prepared) =
          prepare_cancel(
            im_bukrs   = im_bukrs
            im_docno   = im_docno
            im_year    = im_year
            im_type    = im_type
            im_reason  = im_reason
            im_remarks = im_remarks
            iv_rap     = iv_rap
          ).
        IF ls_prepared-success <> abap_true.
          rs_result-message = ls_prepared-message.
          RETURN.
        ENDIF.
        IF ls_prepared-irn <> CONV string( is_claim-irn )
           OR ls_prepared-gstin <> CONV string( is_claim-gstin ).
          rs_result-message = 'Cancellation claim IRN or GSTIN mismatch.'.
          RETURN.
        ENDIF.
        DATA(ls_window) = check_live_window( ls_prepared-ack_date ).
        IF ls_window-allowed <> abap_true.
          rs_result-message = ls_window-message.
          RETURN.
        ENDIF.

        IF iv_rap = abap_true.
          SELECT SINGLE einv_can_json
            FROM ztsd_einv_json
            WHERE bukrs = @im_bukrs
              AND docno = @im_docno
              AND doc_year = @im_year
              AND doc_type = @im_type
            INTO @DATA(lv_persisted_cancel).
          IF sy-subrc <> 0 OR iv_expected_json IS INITIAL
             OR CONV string( lv_persisted_cancel ) <> iv_expected_json
             OR ls_prepared-json_payload <> iv_expected_json.
            rs_result-message = 'The committed cancellation JSON does not match the request.'.
            RETURN.
          ENDIF.
        ENDIF.

        "==============================================
        " STEP 03 - Read existing API configuration
        "==============================================
        SELECT param1,
               param2,
               param3
          FROM zei_api_url
          WHERE method = 'CAN_EINV'
            AND param1 = @ls_prepared-gstin
          INTO TABLE @DATA(lt_config).
        IF lines( lt_config ) <> 1.
          rs_result-message =
            'Cancellation API configuration missing '
            && 'or duplicated.'.
          RETURN.
        ENDIF.
        DATA(ls_config) = lt_config[ 1 ].
        IF ls_config-param2 IS INITIAL
           OR ls_config-param3 IS INITIAL.
          rs_result-message =
            'Cancellation API credentials are missing.'.
          RETURN.
        ENDIF.
        DATA(lv_username) =
          CONV string( ls_config-param2 ).
        DATA(lv_token) =
          |Token { ls_config-param3 }|.
        "==============================================
        " STEP 04 - Resolve communication destination
        "==============================================
        DATA(lo_destination) =
          cl_http_destination_provider=>create_by_comm_arrangement(
              comm_scenario = CONV #( gc_comm_scenario )
              service_id    = CONV #( gc_service_id )
            ).
        lo_http_client =
          cl_web_http_client_manager=>create_by_http_destination(
              i_destination = lo_destination
            ).
        "==============================================
        " STEP 05 - Prepare HTTP headers
        "==============================================
        DATA(lo_request) =
          lo_http_client->get_http_request( ).
        lo_request->set_header_field(
          i_name  = 'Content-Type'
          i_value = 'application/json'
        ).
        lo_request->set_header_field(
          i_name  = 'Accept'
          i_value = 'application/json'
        ).
        lo_request->set_header_field(
          i_name  = 'Authorization'
          i_value = lv_token
        ).
        lo_request->set_header_field(
          i_name  = 'username'
          i_value = lv_username
        ).
        lo_request->set_header_field(
          i_name  = 'gstin'
          i_value = ls_prepared-gstin
        ).
        "==============================================
        " STEP 06 - Set cancellation payload
        "==============================================
        lo_request->set_text(
          i_text = COND string(
            WHEN iv_rap = abap_true THEN iv_expected_json
            ELSE ls_prepared-json_payload
          )
        ).
        "==============================================
        " STEP 07 - Execute cancellation API
        "
        " Not reachable while switches are disabled.
        "==============================================
        "Repeat statutory time check immediately before POST.
        "Keep the common close path even when the window expires.
        ls_window = check_live_window( ls_prepared-ack_date ).
        IF ls_window-allowed <> abap_true.
          rs_result-message = ls_window-message.
        ELSE.
          rs_result-post_attempted = abap_true.
          DATA(lo_response) =
            lo_http_client->execute(
              i_method = if_web_http_client=>post
            ).
          "==============================================
          " STEP 08 - Capture provider response
          "==============================================
          DATA(ls_http_status) =
            lo_response->get_status( ).
          rs_result-http_code =
            ls_http_status-code.
          rs_result-response_body =
            lo_response->get_text( ).
          rs_result-status = 'R'.
          rs_result-message =
            |Cancellation HTTP response: | &&
            |{ rs_result-http_code }|.
        ENDIF.
      CATCH cx_root.
        IF rs_result-post_attempted = abap_true.
          "Cancellation may already have taken place.
          rs_result-status = 'U'.
          rs_result-message =
            'Cancellation outcome unknown. '
            && 'Reconciliation required.'.
        ELSE.
          rs_result-status = 'E'.
          rs_result-message =
            'Cancellation request preparation failed.'.
        ENDIF.
    ENDTRY.
    "==================================================
    " STEP 09 - Close HTTP client
    "==================================================
    IF lo_http_client IS BOUND.
      TRY.
          lo_http_client->close( ).
        CATCH cx_root.
          "Do not overwrite the original API outcome.
      ENDTRY.
    ENDIF.
    "==================================================
    " IMPORTANT
    "
    " No IRN status update
    " No log insertion
    " No JSON overwrite
    " No COMMIT WORK
    " No COMMIT ENTITIES
    " No automatic retry
    "==================================================
  ENDMETHOD.

  METHOD validate_original_invoice.

    TYPES:
      BEGIN OF ty_docdtls,
        typ TYPE string,
        no  TYPE string,
        dt  TYPE string,
      END OF ty_docdtls,

      BEGIN OF ty_buyerdtls,
        gstin TYPE string,
      END OF ty_buyerdtls,

      BEGIN OF ty_sellerdtls,
        gstin TYPE string,
      END OF ty_sellerdtls,

      BEGIN OF ty_trandtls,
        taxsch      TYPE string,
        suptyp      TYPE string,
        regrev      TYPE string,
        igstonintra TYPE string,
      END OF ty_trandtls,

      BEGIN OF ty_header,
        version    TYPE string,
        docdtls    TYPE ty_docdtls,
        buyerdtls  TYPE ty_buyerdtls,
        sellerdtls TYPE ty_sellerdtls,
        trandtls   TYPE ty_trandtls,
      END OF ty_header.

    DATA ls_header TYPE ty_header.

    CLEAR rv_error.

    IF iv_json IS INITIAL.
      rv_error = 'Original generation JSON is unavailable.'.
      RETURN.
    ENDIF.

    TRY.

        /ui2/cl_json=>deserialize(
          EXPORTING
            json = iv_json
          CHANGING
            data = ls_header
        ).

      CATCH cx_root.
        rv_error = 'Original generation JSON is invalid.'.
        RETURN.

    ENDTRY.

    "Cancellation permitted for statutory invoices
    "and credit notes
    IF ls_header-docdtls-typ <> 'INV'
       AND ls_header-docdtls-typ <> 'CRN'.

      rv_error =
        'Cancellation is permitted only for RCM INV or CRN documents.'.
      RETURN.

    ENDIF.

    "Verify original statutory document classification
    IF iv_expected_doc_type IS NOT INITIAL
       AND ls_header-docdtls-typ <> iv_expected_doc_type.

      rv_error =
        'Original RCM statutory document type mismatch.'.
      RETURN.

    ENDIF.

    "Validate original RCM transaction attributes
    IF ls_header-version <> '1.1'
       OR ls_header-trandtls-taxsch <> 'GST'
       OR ls_header-trandtls-regrev <> 'Y'
       OR ls_header-trandtls-igstonintra <> 'N'
       OR ( ls_header-trandtls-suptyp <> 'RCMDOM'
            AND ls_header-trandtls-suptyp <> 'RCMIMP' )
       OR ls_header-sellerdtls-gstin <> 'URP'.

      rv_error = 'Original RCM transaction attributes are invalid.'.
      RETURN.

    ENDIF.

    "Validate persisted request identity
    IF is_request-odn IS INITIAL
       OR is_request-odn_date IS INITIAL
       OR strlen( is_request-gstin ) <> 15.

      rv_error = 'Original generation request identity is incomplete.'.
      RETURN.

    ENDIF.

    DATA(lv_date) = is_request-odn_date.

    DATA(lv_expected_date) =
      |{ lv_date+6(2) }/{ lv_date+4(2) }/{ lv_date(4) }|.

    IF ls_header-docdtls-no <> CONV string( is_request-odn )
       OR ls_header-docdtls-dt <> lv_expected_date
       OR ls_header-buyerdtls-gstin <>
            CONV string( is_request-gstin ).

      rv_error = 'Original generation JSON identity mismatch.'.
      RETURN.

    ENDIF.

  ENDMETHOD.
ENDCLASS.
