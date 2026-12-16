CLASS zcl_einv_rcm_buyer_test DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_oo_adt_classrun.

ENDCLASS.



CLASS ZCL_EINV_RCM_BUYER_TEST IMPLEMENTATION.


  METHOD if_oo_adt_classrun~main.

    DATA:
      lv_bukrs TYPE bukrs VALUE '1000',
      lv_docno TYPE zei_j_1ig_docno VALUE '5100000040',
      lv_year  TYPE gjahr VALUE '2026',
      lv_status TYPE c LENGTH 1,
      lv_message TYPE string,
      lv_gstin TYPE string,
      lv_name_candidate TYPE string.

    TRY.

        DATA(lo_rcm) = NEW zcl_einv_rcm( ).

        out->write( 'RCM BUYER ADDRESS CHECK - REVISION 2' ).
        out->write(
          |Document: { lv_bukrs } / { lv_docno } / { lv_year }|
        ).

        lo_rcm->get_document_data(
          EXPORTING
            im_bukrs   = lv_bukrs
            im_docno   = lv_docno
            im_year    = lv_year
          IMPORTING
            es_header  = DATA(ls_header)
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success.
          out->write(
            |Document check failed: { lv_message }|
          ).
          RETURN.
        ENDIF.

        " Authorization boundary: ordinary CDS read with active DCL.
        " Do not use privileged access for this business-place lookup.
        SELECT companycode,
               businessplace,
               addressid,
               businessplacedescription
          FROM zi_einv_rcm_bp_addr
          WHERE companycode   = @ls_header-companycode
            AND businessplace = @ls_header-businessplace
          INTO TABLE @DATA(lt_allowed_places).

        out->write(
          |Authorized business place rows: { lines( lt_allowed_places ) }|
        ).

        IF lines( lt_allowed_places ) <> 1.
          out->write(
            'ERROR: Business place is not uniquely readable; check data and access.'
          ).
          RETURN.
        ENDIF.

        DATA(ls_allowed_place) = lt_allowed_places[ 1 ].

        IF ls_allowed_place-addressid IS INITIAL.
          out->write(
            'ERROR: The authorized business place has no address reference.'
          ).
          RETURN.
        ENDIF.

        out->write(
          |Payable supplier: { ls_header-supplier }|
        ).

        out->write(
          |Business place  : { ls_allowed_place-businessplace }|
        ).

        out->write(
          |Address reference: { ls_allowed_place-addressid }|
        ).

        " Keep every payable/freight line. A referenced supplier is
        " evidence for review, not an automatic seller substitution.
        SELECT i~accountingdocumentitem,
               i~financialaccounttype,
               i~transactionkey,
               i~supplier,
               s~suppliername,
               s~country,
               i~purchaseorder,
               i~purchaseorderitem,
               i~taxitemgroup,
               i~taxcode,
               i~transactioncurrency,
               i~transactionamount
          FROM zi_einv_rcm_item AS i
          LEFT OUTER JOIN i_supplier AS s
            ON s~supplier = i~supplier
          WHERE i~companycode        = @ls_header-companycode
            AND i~fiscalyear         = @ls_header-fiscalyear
            AND i~accountingdocument = @ls_header-billingdocument
            AND ( i~financialaccounttype = 'K'
               OR i~transactionkey = 'FR1' )
          ORDER BY i~accountingdocumentitem
          INTO TABLE @DATA(lt_parties).

        out->write(
          data = lt_parties
          name = 'PAYABLE_AND_FREIGHT_SUPPLIER_REFERENCES'
        ).

        " This query is restricted to the address obtained above.
        " No caller-supplied or unrestricted address ID is accepted.
        SELECT addressid AS resolvedaddressid,
               addresseename1 AS name1,
               addresseename2 AS name2,
               addresseename3 AS name3,
               addresseename4 AS name4,
               housenumber,
               streetname,
               streetprefixname1 AS streetprefix1,
               streetprefixname2 AS streetprefix2,
               streetsuffixname1 AS streetsuffix1,
               streetsuffixname2 AS streetsuffix2,
               districtname AS district,
               cityname AS city,
               postalcode,
               country,
               region
          FROM i_organizationaddress
          WITH PRIVILEGED ACCESS
          WHERE addressid                 = @ls_allowed_place-addressid
            AND addresspersonid           = ''
            AND addressrepresentationcode = ''
          INTO TABLE @DATA(lt_addresses).

        out->write(
          |Organization address rows: { lines( lt_addresses ) }|
        ).

        IF lines( lt_addresses ) <> 1.
          out->write(
            |ERROR: Standard organization address is not unique or missing | &&
            |for AddressID { ls_allowed_place-addressid }.|
          ).

          out->write(
            'Selection uses blank person ID and blank address representation.'
          ).

          RETURN.
        ENDIF.

        DATA(ls_address) = lt_addresses[ 1 ].

        out->write( 'BUYER ADDRESS SOURCE VALUES' ).

        out->write(
          |Address ID     : { ls_address-resolvedaddressid }|
        ).

        out->write(
          |Name 1         : { ls_address-name1 }|
        ).

        out->write(
          |Name 2         : { ls_address-name2 }|
        ).

        out->write(
          |Name 3         : { ls_address-name3 }|
        ).

        out->write(
          |Name 4         : { ls_address-name4 }|
        ).

        out->write(
          |House number   : { ls_address-housenumber }|
        ).

        out->write(
          |Street         : { ls_address-streetname }|
        ).

        out->write(
          |Street prefix 1: { ls_address-streetprefix1 }|
        ).

        out->write(
          |Street prefix 2: { ls_address-streetprefix2 }|
        ).

        out->write(
          |Street suffix 1: { ls_address-streetsuffix1 }|
        ).

        out->write(
          |Street suffix 2: { ls_address-streetsuffix2 }|
        ).

        out->write(
          |District       : { ls_address-district }|
        ).

        out->write(
          |City           : { ls_address-city }|
        ).

        out->write(
          |Postal code    : { ls_address-postalcode }|
        ).

        out->write(
          |Country        : { ls_address-country }|
        ).

        out->write(
          |SAP region     : { ls_address-region }|
        ).

        CONCATENATE ls_address-name1
                    ls_address-name2
                    ls_address-name3
                    ls_address-name4
          INTO lv_name_candidate
          SEPARATED BY space.

        CONDENSE lv_name_candidate.

        out->write(
          |Name candidate : { lv_name_candidate }|
        ).

        lo_rcm->get_recipient_gstin(
          EXPORTING
            im_bukrs   = ls_allowed_place-companycode
            im_bupla   = ls_allowed_place-businessplace
          IMPORTING
            ev_gstin   = lv_gstin
            ev_status  = lv_status
            ev_message = lv_message
        ).

        IF lv_status <> zcl_einv_rcm=>gc_success.
          out->write(
            |GSTIN check failed: { lv_message }|
          ).
          RETURN.
        ENDIF.

        out->write(
          |Recipient GSTIN: { lv_gstin }|
        ).

        out->write(
          'Buyer address source read completed.'
        ).

        out->write(
          'Review the returned name/address and freight supplier role before JSON mapping.'
        ).

        out->write(
          'Place of supply, self-invoice identity and schema version remain separate inputs.'
        ).

      CATCH cx_root INTO DATA(lx_error).

        out->write(
          |Buyer address read failed: { lx_error->get_text( ) }|
        ).

    ENDTRY.

  ENDMETHOD.
ENDCLASS.
