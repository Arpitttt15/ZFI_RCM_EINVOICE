
CLASS zcl_einv_rcm_rate_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.

    INTERFACES if_oo_adt_classrun.

  PROTECTED SECTION.

  PRIVATE SECTION.

ENDCLASS.



CLASS ZCL_EINV_RCM_RATE_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    CONSTANTS:
      lc_separator TYPE string VALUE
        '=================================================='.


    "--------------------------------------------------
    " 1. GST rate determination test
    "--------------------------------------------------

    out->write( lc_separator ).

    out->write(
      'RCM E-INVOICE - GST RATE CONFIGURATION TEST'
    ).

    out->write( lc_separator ).


    "--------------------------------------------------
    " 2. Tax Code J2 - Non-PO RCM
    "--------------------------------------------------

    SELECT *
      FROM i_taxcoderate
      WHERE taxcode = 'J2'
      INTO TABLE @DATA(lt_j2).

    out->write(
      'TAX CODE J2 - NON-PO RCM'
    ).

    out->write(
      |Record Count: { lines( lt_j2 ) }|
    ).

    out->write( lt_j2 ).

    out->write( lc_separator ).


    "--------------------------------------------------
    " 3. Tax Code P5 - Freight CGST/SGST
    "--------------------------------------------------

    SELECT *
      FROM i_taxcoderate
      WHERE taxcode = 'P5'
      INTO TABLE @DATA(lt_p5).

    out->write(
      'TAX CODE P5 - FREIGHT CGST/SGST'
    ).

    out->write(
      |Record Count: { lines( lt_p5 ) }|
    ).

    out->write( lt_p5 ).

    out->write( lc_separator ).


    "--------------------------------------------------
    " 4. Tax Code P7 - Freight IGST
    "--------------------------------------------------

    SELECT *
      FROM i_taxcoderate
      WHERE taxcode = 'P7'
      INTO TABLE @DATA(lt_p7).

    out->write(
      'TAX CODE P7 - FREIGHT IGST'
    ).

    out->write(
      |Record Count: { lines( lt_p7 ) }|
    ).

    out->write( lt_p7 ).

    out->write( lc_separator ).


    "--------------------------------------------------
    " 5. Display diagnostic summary
    "--------------------------------------------------

    out->write(
      'GST RATE CONFIGURATION SUMMARY'
    ).

    out->write(
      |Tax Code J2 : { lines( lt_j2 ) } records|
    ).

    out->write(
      |Tax Code P5 : { lines( lt_p5 ) } records|
    ).

    out->write(
      |Tax Code P7 : { lines( lt_p7 ) } records|
    ).

    out->write( lc_separator ).

    out->write(
      'END OF GST RATE CONFIGURATION TEST'
    ).

    out->write( lc_separator ).

  ENDMETHOD.
ENDCLASS.
