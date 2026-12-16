
CLASS zcl_einv_rcm_rap_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

ENDCLASS.



CLASS ZCL_EINV_RCM_RAP_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    CONSTANTS:

      lc_bukrs TYPE bukrs
               VALUE '1000',

      lc_docno TYPE zei_j_1ig_docno
               VALUE '5100000040',

      lc_year TYPE gjahr
              VALUE '2026'.


    CONSTANTS lc_separator TYPE string VALUE
      '=================================================='.


    out->write( lc_separator ).

    out->write(
      'RCM E-INVOICE - AUTOMATIC RAP JSON TEST'
    ).

    out->write( lc_separator ).

    out->write( |Company Code : { lc_bukrs }| ).

    out->write( |Document No. : { lc_docno }| ).

    out->write( |Fiscal Year  : { lc_year }| ).


    "--------------------------------------------------
    " Execute JSON action without manual parameters
    "--------------------------------------------------

    MODIFY ENTITIES OF zi_billing_inv_rcm

      ENTITY RCMInvoice

      EXECUTE JSON

      FROM VALUE #(

        (

          CompanyCode     = lc_bukrs

          BillingDocument = lc_docno

          FiscalYear      = lc_year

        )

      )

      RESULT DATA(lt_result)

      FAILED DATA(ls_failed)

      REPORTED DATA(ls_reported).


    "--------------------------------------------------
    " Execution summary
    "--------------------------------------------------

    out->write( lc_separator ).

    out->write( 'RAP EXECUTION SUMMARY' ).

    out->write(
      |Result Count : { lines( lt_result ) }|
    ).

    out->write(
      |Failed Count : { lines( ls_failed-rcminvoice ) }|
    ).

    out->write(
      |Message Count: { lines( ls_reported-rcminvoice ) }|
    ).


    "--------------------------------------------------
    " RAP messages
    "--------------------------------------------------

    LOOP AT ls_reported-rcminvoice
      INTO DATA(ls_reported_item).

      IF ls_reported_item-%msg IS BOUND.

        out->write(
          ls_reported_item-%msg->if_message~get_text( )
        ).

      ENDIF.

    ENDLOOP.


    "--------------------------------------------------
    " Failed records
    "--------------------------------------------------

    LOOP AT ls_failed-rcminvoice
      INTO DATA(ls_failed_item).

      out->write(
        |Failed Document: { ls_failed_item-BillingDocument }|
      ).

      out->write(
        |Failure Cause: { ls_failed_item-%fail-cause }|
      ).

    ENDLOOP.


    "--------------------------------------------------
    " Display generated JSON
    "--------------------------------------------------

    LOOP AT lt_result INTO DATA(ls_result).

      out->write( lc_separator ).

      out->write(
        |Status  : { ls_result-%param-Status }|
      ).

      out->write(
        |Message : { ls_result-%param-Message }|
      ).

      out->write( 'Generated JSON:' ).

      out->write(
        ls_result-%param-JsonPayload
      ).

    ENDLOOP.


    "--------------------------------------------------
    " Final test result
    "--------------------------------------------------

    out->write( lc_separator ).

    IF lines( lt_result ) = 1
       AND ls_failed-rcminvoice IS INITIAL.

      DATA(ls_success) = lt_result[ 1 ].

      IF ls_success-%param-Status =
           zcl_einv_rcm=>gc_success
         AND ls_success-%param-JsonPayload
           IS NOT INITIAL.

        out->write( 'TEST RESULT: SUCCESS' ).

      ELSE.

        out->write( 'TEST RESULT: FAILED' ).

      ENDIF.

    ELSE.

      out->write( 'TEST RESULT: FAILED' ).

    ENDIF.


    " Read-only preview: no persistence

    ROLLBACK ENTITIES.


    out->write( lc_separator ).

    out->write(
      'END OF AUTOMATIC RAP JSON TEST'
    ).

  ENDMETHOD.
ENDCLASS.
