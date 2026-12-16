CLASS zcl_einv_rcm_header_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

  PRIVATE SECTION.
    TYPES:
      ty_field_names TYPE STANDARD TABLE OF string WITH EMPTY KEY,

      BEGIN OF ty_field_value,
        field_name  TYPE string,
        state       TYPE c LENGTH 12,
        field_value TYPE string,
      END OF ty_field_value,

      ty_field_values TYPE STANDARD TABLE OF ty_field_value
        WITH EMPTY KEY.

    METHODS inspect_fields
      IMPORTING
        is_record        TYPE any
        it_field_names   TYPE ty_field_names
      RETURNING
        VALUE(rt_values) TYPE ty_field_values.

ENDCLASS.



CLASS ZCL_EINV_RCM_HEADER_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    " Change only these three values for another document.
    DATA:
      lv_bukrs TYPE bukrs VALUE '1000',
      lv_docno TYPE zei_j_1ig_docno VALUE '5100000040',
      lv_year  TYPE gjahr VALUE '2026'.

    DATA:
      lv_source_error TYPE abap_bool,
      lv_status       TYPE c LENGTH 1,
      lv_gstin        TYPE string,
      lv_gst_status   TYPE c LENGTH 1,
      lv_gst_message  TYPE string.

    TRY.

        DATA(lo_rcm) = NEW zcl_einv_rcm( ).

        out->write( 'RCM SELF-INVOICE - HEADER SOURCE CHECK' ).
        out->write( |Company Code : { lv_bukrs }| ).
        out->write( |Document     : { lv_docno }| ).
        out->write( |Fiscal Year  : { lv_year }| ).
        out->write( 'Purpose: read source data for the header mapping.' ).

        " Reuse the existing document eligibility checks.
        lo_rcm->get_document_data(
          EXPORTING
            im_bukrs   = lv_bukrs
            im_docno   = lv_docno
            im_year    = lv_year
          IMPORTING
            es_header  = DATA(ls_header)
            ev_status  = lv_status
            ev_message = DATA(lv_message)
        ).

        out->write( |Document check status : { lv_status }| ).
        out->write( |Document check message: { lv_message }| ).

        IF lv_status <> zcl_einv_rcm=>gc_success.
          out->write( 'Header source check stopped at document eligibility.' ).
          RETURN.
        ENDIF.

        out->write( '01 - POSTED DOCUMENT CONTEXT' ).
        out->write( |FI Document Type: { ls_header-billingdocumenttype }| ).
        out->write( |Document Date   : { ls_header-billingdocumentdate DATE = ISO }| ).
        out->write( |Posting Date    : { ls_header-postingdate DATE = ISO }| ).
        out->write( |Supplier        : { ls_header-supplier }| ).
        out->write( |Business Partner: { ls_header-businesspartner }| ).
        out->write( |Business Place  : { ls_header-businessplace }| ).
        out->write( |Supplier GSTIN  : { ls_header-suppliergstin }| ).
        out->write( |Unregistered    : { ls_header-isunregistered }| ).
        out->write( |Currency        : { ls_header-companycodecurrency }| ).
        out->write( 'These are FI dates; self-invoice number/date are not assigned.' ).

        " One master record, restricted to the payable-line supplier.
        " SELECT * permits inspection of optional address fields without
        " making an unknown optional column prevent class activation.
        " Only the allowlisted fields below are written to the console.
        SELECT *
          FROM i_supplier
          WHERE supplier = @ls_header-supplier
          INTO TABLE @DATA(lt_suppliers).

        out->write( '02 - SUPPLIER MASTER (CURRENT DATA)' ).
        out->write( |Supplier record count: { lines( lt_suppliers ) }| ).

        IF lines( lt_suppliers ) = 1.

          DATA(ls_supplier) = lt_suppliers[ 1 ].

          DATA(lt_supplier_fields) = inspect_fields(
            is_record = ls_supplier
            it_field_names = VALUE #(
              ( `SUPPLIER` )
              ( `SUPPLIERNAME` )
              ( `SUPPLIERFULLNAME` )
              ( `ADDRESSID` )
              ( `COUNTRY` )
              ( `REGION` )
              ( `CITYNAME` )
              ( `POSTALCODE` )
              ( `STREETNAME` )
              ( `HOUSENUMBER` )
            )
          ).

          out->write(
            data = lt_supplier_fields
            name = 'SUPPLIER_HEADER_SOURCES'
          ).

          IF ls_supplier-country IS INITIAL.
            lv_source_error = abap_true.
            out->write( 'ERROR: Supplier country is blank.' ).
          ELSEIF ls_supplier-country = 'IN'.
            out->write( 'Supplier country is IN (India).' ).
            out->write( 'Review the transaction before selecting domestic RCM.' ).
          ELSE.
            out->write( |Supplier country is { ls_supplier-country }.| ).
            out->write(
              'Review whether this transaction qualifies as an import of services.'
            ).
            out->write( 'A blank GSTIN does not establish the supply type.' ).
          ENDIF.

          IF ls_supplier-addressid IS INITIAL.
            lv_source_error = abap_true.
            out->write( 'ERROR: Supplier address reference is blank.' ).
          ENDIF.

          IF ls_supplier-suppliername IS INITIAL
             AND ls_supplier-supplierfullname IS INITIAL.
            lv_source_error = abap_true.
            out->write( 'ERROR: Supplier name fields are blank.' ).
          ENDIF.

          out->write( 'Supplier master data is not a historical invoice snapshot.' ).

        ELSE.
          lv_source_error = abap_true.
          out->write(
            'ERROR: Supplier master is not uniquely readable; check data and access.'
          ).
        ENDIF.

        " Use the business place posted on this accounting document.
        SELECT companycode,
               businessplace,
               addressid,
               businessplacestartdate,
               businessplaceenddate,
               businessplacedescription
          FROM i_businessplace
          WHERE companycode   = @ls_header-companycode
            AND businessplace = @ls_header-businessplace
          INTO TABLE @DATA(lt_business_places).

        out->write( '03 - BUSINESS PLACE MASTER' ).
        out->write( |Business place record count: { lines( lt_business_places ) }| ).
        out->write(
          data = lt_business_places
          name = 'BUSINESS_PLACE_HEADER_SOURCES'
        ).

        IF lines( lt_business_places ) = 1.

          DATA(ls_business_place) = lt_business_places[ 1 ].

          IF ls_business_place-addressid IS INITIAL.
            lv_source_error = abap_true.
            out->write( 'ERROR: Business place address reference is blank.' ).
          ENDIF.

          IF ls_business_place-businessplacestartdate IS NOT INITIAL
             AND ls_header-postingdate <
                 ls_business_place-businessplacestartdate.
            lv_source_error = abap_true.
            out->write( 'REVIEW: Posting date precedes business place validity.' ).
          ENDIF.

          IF ls_business_place-businessplaceenddate IS NOT INITIAL
             AND ls_header-postingdate >
                 ls_business_place-businessplaceenddate.
            lv_source_error = abap_true.
            out->write( 'REVIEW: Posting date follows business place validity.' ).
          ENDIF.

          out->write(
            'BusinessPlaceDescription is a source label; verify the registered legal name.'
          ).

        ELSE.
          lv_source_error = abap_true.
          out->write(
            'ERROR: Business place is not uniquely readable; check data and access.'
          ).
        ENDIF.

        " Reuse the tested GSTIN lookup, including its ambiguity check.
        lo_rcm->get_recipient_gstin(
          EXPORTING
            im_bukrs   = ls_header-companycode
            im_bupla   = ls_header-businessplace
          IMPORTING
            ev_gstin   = lv_gstin
            ev_status  = lv_gst_status
            ev_message = lv_gst_message
        ).

        out->write( '04 - RECIPIENT GST REGISTRATION' ).
        out->write( |GSTIN check status : { lv_gst_status }| ).
        out->write( |GSTIN check message: { lv_gst_message }| ).

        IF lv_gst_status = zcl_einv_rcm=>gc_success.
          out->write( |Recipient GSTIN: { lv_gstin }| ).
          out->write( 'GSTIN source: I_IN_BusinessPlaceTaxDetail.' ).
        ELSE.
          lv_source_error = abap_true.
        ENDIF.

        out->write( '05 - SOURCE CHECK SUMMARY' ).

        IF lv_source_error = abap_true.
          out->write( 'REVIEW REQUIRED: See the source checks above.' ).
        ELSE.
          out->write( 'Source check completed; review the returned header values.' ).
        ENDIF.

        out->write( 'Full header mapping still requires:' ).
        out->write( '1. Supplier address and supplier GST state-code mapping.' ).
        out->write( '2. Business place registered legal name and full address.' ).
        out->write( '3. Transaction place of supply and RCM supply classification.' ).
        out->write( '4. Self-invoice number/date and accepted payload schema version.' ).
        out->write( 'This result is source evidence, not a submission-ready JSON.' ).

      CATCH cx_root INTO DATA(lx_error).
        out->write( |Header source check failed: { lx_error->get_text( ) }| ).
    ENDTRY.

  ENDMETHOD.


  METHOD inspect_fields.

    FIELD-SYMBOLS <lv_field> TYPE any.

    LOOP AT it_field_names INTO DATA(lv_field_name).

      DATA(ls_value) = VALUE ty_field_value(
        field_name = lv_field_name
        state      = 'NOT_EXPOSED'
      ).

      UNASSIGN <lv_field>.
      ASSIGN COMPONENT lv_field_name OF STRUCTURE is_record
        TO <lv_field>.

      IF sy-subrc = 0.
        IF <lv_field> IS INITIAL.
          ls_value-state = 'BLANK'.
        ELSE.
          ls_value-state = 'VALUE'.
          ls_value-field_value = |{ <lv_field> }|.
        ENDIF.
      ENDIF.

      APPEND ls_value TO rt_values.

    ENDLOOP.

  ENDMETHOD.
ENDCLASS.
