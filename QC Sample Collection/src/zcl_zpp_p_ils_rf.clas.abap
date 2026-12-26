CLASS zcl_zpp_p_ils_rf DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_http_extension.

    TYPES:
      BEGIN OF ty_chemist,
        id   TYPE string,
        name TYPE string,
      END OF ty_chemist,
      tt_chemist TYPE STANDARD TABLE OF ty_chemist WITH EMPTY KEY.

    TYPES:
      BEGIN OF ty_package,
        item_no          TYPE string,
        package_no       TYPE string,
        raw_package_no   TYPE string,
        package_type     TYPE string,
        quantity         TYPE string,
        uom              TYPE string,
        is_sampled       TYPE abap_bool,
      END OF ty_package,
      tt_package TYPE STANDARD TABLE OF ty_package WITH EMPTY KEY.

    TYPES:
      BEGIN OF ty_lot_response,
        ok                   TYPE abap_bool,
        error_code           TYPE string,
        error_message        TYPE string,
        inspection_lot       TYPE string,
        plant                TYPE string,
        plant_name           TYPE string,
        material             TYPE string,
        material_desc        TYPE string,
        batch                TYPE string,
        supplier_batch       TYPE string,
        storage_location     TYPE string,
        insp_lot_origin      TYPE string,
        insp_lot_orig_text   TYPE string,
        inspection_type      TYPE string,
        status               TYPE string,
        is_ud_closed         TYPE abap_bool,
        mfg_date             TYPE string,
        expiry_date          TYPE string,
        total_packages       TYPE i,
        required_samples     TYPE i,
        scanned_samples      TYPE i,
        sample_picked_by     TYPE string,
        sample_picked_name   TYPE string,
        sample_received_by   TYPE string,
        sample_received_name TYPE string,
        packages             TYPE tt_package,
        chemists             TYPE tt_chemist,
      END OF ty_lot_response.

    CLASS-METHODS calc_required_samples
      IMPORTING iv_total      TYPE i
      RETURNING VALUE(rv_req) TYPE i.

    CLASS-METHODS strip_leading_zeros
      IMPORTING iv_val        TYPE clike
      RETURNING VALUE(rv_out) TYPE string.

    CLASS-METHODS get_lot_payload
      IMPORTING iv_prueflos    TYPE clike
      RETURNING VALUE(rs_resp) TYPE ty_lot_response.

    CLASS-METHODS save_lot_payload
      IMPORTING iv_prueflos      TYPE clike
                iv_status        TYPE clike
                iv_picked_by     TYPE clike
                iv_picked_name   TYPE clike
                iv_received_by   TYPE clike
                iv_received_name TYPE clike
                it_selected_pkg  TYPE string_table
      RETURNING VALUE(rs_resp)   TYPE ty_lot_response.

ENDCLASS.

CLASS zcl_zpp_p_ils_rf IMPLEMENTATION.

  METHOD calc_required_samples.
    IF iv_total <= 0.
      rv_req = 0.
      RETURN.
    ENDIF.
    DATA(lv_sqrt) = sqrt( CONV f( iv_total ) ).
    DATA(lv_calc) = CONV i( ceil( lv_sqrt ) ) + 1.
    rv_req = COND i( WHEN lv_calc > iv_total THEN iv_total ELSE lv_calc ).
  ENDMETHOD.

  METHOD strip_leading_zeros.
    rv_out = condense( CONV string( iv_val ) ).
    SHIFT rv_out LEFT DELETING LEADING '0'.
    IF rv_out IS INITIAL AND iv_val IS NOT INITIAL.
      rv_out = '0'.
    ENDIF.
  ENDMETHOD.

  METHOD get_lot_payload.
    DATA: lv_lot        TYPE qals-prueflos,
          ls_hdr        TYPE zpp_t_002,
          lt_item       TYPE STANDARD TABLE OF zpp_t_003,
          lt_sys_status TYPE STANDARD TABLE OF bapi2045ss,
          lt_usr_status TYPE STANDARD TABLE OF bapi2045us,
          ls_ret        TYPE bapireturn1,
          lv_plant_desc TYPE t001w-name1.

    lv_lot = |{ condense( CONV string( iv_prueflos ) ) ALPHA = IN }|.
    DATA(lv_lot_out) = strip_leading_zeros( lv_lot ).
    rs_resp-inspection_lot = lv_lot_out.

    " 1. QALS check (matches ZPP_P_ILS_F01 validation_enter_9001)
    SELECT * FROM qals INTO TABLE @DATA(it_qals) WHERE prueflos = @lv_lot.
    IF it_qals IS INITIAL.
      rs_resp-ok            = abap_false.
      rs_resp-error_code    = 'NOT_FOUND'.
      rs_resp-error_message = |Inspection Lot { lv_lot_out } does not exist.|.
      RETURN.
    ENDIF.

    " 2. System status check (BAPI_INSPLOT_GETSTATUS from ZPP_P_ILS_F01)
    CALL FUNCTION 'BAPI_INSPLOT_GETSTATUS'
      EXPORTING
        number        = lv_lot
        language      = sy-langu
      IMPORTING
        return        = ls_ret
      TABLES
        system_status = lt_sys_status
        user_status   = lt_usr_status.

    LOOP AT lt_sys_status INTO DATA(ls_sys).
      IF ls_sys-sys_status = 'I0224' OR ls_sys-sys_status = 'I0220'.
        rs_resp-is_ud_closed = abap_true.
      ENDIF.
    ENDLOOP.

    " 3. Existing saved status from ZPP_T_002 / ZPP_T_003
    SELECT SINGLE * FROM zpp_t_002 INTO @DATA(ls_saved_hdr) WHERE zprueflos = @lv_lot.
    IF sy-subrc = 0.
      ls_hdr-zstatus        = ls_saved_hdr-zstatus.
      ls_hdr-zsample_p      = ls_saved_hdr-zsample_p.
      ls_hdr-zsample_r      = ls_saved_hdr-zsample_r.
      ls_hdr-zsample_p_desc = ls_saved_hdr-zsample_p_desc.
      ls_hdr-zsample_r_desc = ls_saved_hdr-zsample_r_desc.
      IF ls_saved_hdr-zstatus = 'RELEASED'.
        rs_resp-is_ud_closed = abap_true.
      ENDIF.
    ELSE.
      ls_hdr-zstatus   = 'SAMPLE PICKED'.
      ls_hdr-zsample_p = sy-uname.
      ls_hdr-zsample_r = sy-uname.
    ENDIF.

    SELECT * FROM zpp_t_003 INTO TABLE @DATA(it_zpp_t_003_val) WHERE zprueflos = @lv_lot.

    " 4. Fetch MSEG, LTBP, LTAP, T001W, TQ31T, LQUA (same flow as ZPP_P_ILS_F01)
    SELECT mblnr, mjahr, zeile, tbnum, tbpos, hsdat, werks, charg
      FROM mseg
      INTO TABLE @DATA(it_mseg)
      FOR ALL ENTRIES IN @it_qals
      WHERE charg = @it_qals-charg
        AND mblnr = @it_qals-mblnr
        AND mjahr = @it_qals-mjahr
        AND werks = @it_qals-werk.

    IF it_mseg IS NOT INITIAL.
      SELECT tbnum, tbpos, matnr, tanum, werks
        FROM ltbp
        INTO TABLE @DATA(it_ltbp)
        FOR ALL ENTRIES IN @it_mseg
        WHERE tbnum = @it_mseg-tbnum
          AND tbpos = @it_mseg-tbpos
          AND werks = @it_mseg-werks
          AND charg = @it_mseg-charg.

      IF it_ltbp IS NOT INITIAL.
        SELECT lgnum, tanum, tapos, tbpos, matnr, nlenr, vista
          FROM ltap
          INTO TABLE @DATA(it_ltap)
          FOR ALL ENTRIES IN @it_ltbp
          WHERE tanum = @it_ltbp-tanum
            AND tbpos = @it_ltbp-tbpos
            AND matnr = @it_ltbp-matnr.
        SORT it_ltap ASCENDING BY tapos.
      ENDIF.
    ENDIF.

    READ TABLE it_qals INTO DATA(wa_qals) INDEX 1.
    ls_hdr-zprueflos = wa_qals-prueflos.
    ls_hdr-zwerk     = wa_qals-werk.
    CALL FUNCTION 'CONVERSION_EXIT_MATN1_OUTPUT'
      EXPORTING
        input  = wa_qals-matnr
      IMPORTING
        output = ls_hdr-zmatnr.
    SELECT SINGLE maktx FROM makt INTO @ls_hdr-zmaktx
      WHERE matnr = @wa_qals-matnr AND spras = @sy-langu.
    IF ls_hdr-zmaktx IS INITIAL.
      ls_hdr-zmaktx = wa_qals-ktextmat.
    ENDIF.
    ls_hdr-zcharg    = wa_qals-charg.
    ls_hdr-zlgort    = wa_qals-lagortchrg.
    ls_hdr-zlichn    = wa_qals-lichn.
    ls_hdr-zherkunft = wa_qals-herkunft.
    ls_hdr-zart      = wa_qals-art.
    ls_hdr-zvfdat    = wa_qals-vfdat.
    IF wa_qals-stat35 = 'X'.
      rs_resp-is_ud_closed = abap_true.
    ENDIF.

    SELECT SINGLE name1 FROM t001w INTO @lv_plant_desc WHERE werks = @ls_hdr-zwerk.
    SELECT SINGLE herktxt FROM tq31t INTO @ls_hdr-zherktxt
      WHERE herkunft = @ls_hdr-zherkunft AND sprache = @sy-langu.

    READ TABLE it_mseg INTO DATA(wa_mseg) INDEX 1.
    IF sy-subrc = 0.
      ls_hdr-zhsdat = wa_mseg-hsdat.
    ENDIF.
    IF ls_hdr-zhsdat IS INITIAL AND ls_saved_hdr-zhsdat IS NOT INITIAL.
      ls_hdr-zhsdat = ls_saved_hdr-zhsdat.
    ENDIF.

    IF it_zpp_t_003_val IS NOT INITIAL.
      lt_item = it_zpp_t_003_val.
    ELSEIF it_ltap IS NOT INITIAL.
      READ TABLE it_ltbp INTO DATA(wa_ltbp) INDEX 1.
      DATA(lv_sl) = 0.
      LOOP AT it_ltap INTO DATA(wa_ltap) WHERE tanum = wa_ltbp-tanum AND matnr = wa_ltbp-matnr.
        lv_sl += 1.
        APPEND VALUE zpp_t_003(
          zprueflos = lv_lot
          zsl       = condense( CONV string( lv_sl ) )
          znlenr    = |{ wa_ltap-nlenr ALPHA = OUT }|
          zvista    = wa_ltap-vista
        ) TO lt_item.
      ENDLOOP.
    ELSEIF lv_lot+0(2) = '09'.
      SELECT lenum, lgtyp, charg, werks, gesme, gewei
        FROM lqua
        INTO TABLE @DATA(it_lqua)
        WHERE charg = @wa_qals-charg
          AND werks = @wa_qals-werk
          AND lgtyp IN ('Z01','QC1')
        ORDER BY lenum.
      lv_sl = 0.
      LOOP AT it_lqua INTO DATA(wa_lqua).
        lv_sl += 1.
        APPEND VALUE zpp_t_003(
          zprueflos = lv_lot
          zsl       = condense( CONV string( lv_sl ) )
          znlenr    = wa_lqua-lenum
          zvista    = wa_lqua-gesme
        ) TO lt_item.
      ENDLOOP.
    ELSEIF lv_lot+0(2) = '04' AND ls_hdr-zcharg IS NOT INITIAL.
      SELECT FROM vekp
        FIELDS exidv AS znlenr, ntgew AS zvista
        WHERE venum IN ( SELECT FROM vepo FIELDS venum WHERE charg = @ls_hdr-zcharg )
        INTO TABLE @DATA(lt_vekp_04).
      lv_sl = 0.
      LOOP AT lt_vekp_04 INTO DATA(ls_v04).
        lv_sl += 1.
        APPEND VALUE zpp_t_003(
          zprueflos = lv_lot
          zsl       = condense( CONV string( lv_sl ) )
          znlenr    = ls_v04-znlenr
          zvista    = ls_v04-zvista
        ) TO lt_item.
      ENDLOOP.
    ENDIF.

    " 5. Build package response & counts
    DATA(lv_scanned) = 0.
    LOOP AT lt_item INTO DATA(ls_itm).
      DATA(lv_sampled) = xsdbool( ls_itm-zs_status = 'X' ).
      IF lv_sampled = abap_true.
        lv_scanned += 1.
      ENDIF.
      APPEND VALUE ty_package(
        item_no        = condense( CONV string( ls_itm-zsl ) )
        package_no     = strip_leading_zeros( ls_itm-znlenr )
        raw_package_no = condense( CONV string( ls_itm-znlenr ) )
        package_type   = COND #( WHEN lv_lot+0(2) = '04' OR lv_lot+0(2) = '05' THEN 'HU' ELSE 'SU' )
        quantity       = condense( CONV string( ls_itm-zvista ) )
        uom            = wa_qals-mengeneinh
        is_sampled     = lv_sampled
      ) TO rs_resp-packages.
    ENDLOOP.

    DATA(lv_tot) = lines( rs_resp-packages ).
    DATA(lv_req) = calc_required_samples( lv_tot ).

    IF ls_hdr-zsample_p_desc IS INITIAL.
      SELECT SINGLE picked_by FROM zqm_t_005 INTO @ls_hdr-zsample_p_desc WHERE picked_by_u = @ls_hdr-zsample_p.
      IF ls_hdr-zsample_p_desc IS INITIAL.
        SELECT SINGLE name_textc FROM user_addr INTO @ls_hdr-zsample_p_desc WHERE bname = @ls_hdr-zsample_p.
      ENDIF.
    ENDIF.
    IF ls_hdr-zsample_r_desc IS INITIAL.
      SELECT SINGLE received_by FROM zqm_t_005 INTO @ls_hdr-zsample_r_desc WHERE received_by_u = @ls_hdr-zsample_r.
      IF ls_hdr-zsample_r_desc IS INITIAL.
        SELECT SINGLE name_textc FROM user_addr INTO @ls_hdr-zsample_r_desc WHERE bname = @ls_hdr-zsample_r.
      ENDIF.
    ENDIF.

    " Fetch chemist value help from ZQM_T_005
    SELECT DISTINCT picked_by_u AS id, picked_by AS name
      FROM zqm_t_005
      WHERE plant = @ls_hdr-zwerk
      INTO TABLE @rs_resp-chemists.

    rs_resp-ok                   = xsdbool( lv_tot > 0 ).
    IF lv_tot = 0.
      rs_resp-error_code    = 'NO_STOCK'.
      rs_resp-error_message = |No WM/HU stock posted yet for Inspection Lot { lv_lot_out }.|.
    ELSEIF rs_resp-is_ud_closed = abap_true.
      rs_resp-error_code    = 'UD_CLOSED'.
      rs_resp-error_message = |Inspection Lot { lv_lot_out } is already released / Usage Decision made.|.
    ENDIF.

    rs_resp-plant                = ls_hdr-zwerk.
    rs_resp-plant_name           = lv_plant_desc.
    rs_resp-material             = strip_leading_zeros( ls_hdr-zmatnr ).
    rs_resp-material_desc        = ls_hdr-zmaktx.
    rs_resp-batch                = ls_hdr-zcharg.
    rs_resp-supplier_batch       = ls_hdr-zlichn.
    rs_resp-storage_location     = ls_hdr-zlgort.
    rs_resp-insp_lot_origin      = ls_hdr-zherkunft.
    rs_resp-insp_lot_orig_text   = ls_hdr-zherktxt.
    rs_resp-inspection_type      = ls_hdr-zart.
    rs_resp-status               = ls_hdr-zstatus.
    rs_resp-mfg_date             = COND #( WHEN ls_hdr-zhsdat <> '00000000' THEN ls_hdr-zhsdat ELSE '' ).
    rs_resp-expiry_date          = COND #( WHEN ls_hdr-zvfdat <> '00000000' THEN ls_hdr-zvfdat ELSE '' ).
    rs_resp-total_packages       = lv_tot.
    rs_resp-required_samples     = lv_req.
    rs_resp-scanned_samples      = lv_scanned.
    rs_resp-sample_picked_by     = ls_hdr-zsample_p.
    rs_resp-sample_picked_name   = ls_hdr-zsample_p_desc.
    rs_resp-sample_received_by   = ls_hdr-zsample_r.
    rs_resp-sample_received_name = ls_hdr-zsample_r_desc.
  ENDMETHOD.

  METHOD save_lot_payload.
    rs_resp = get_lot_payload( iv_prueflos ).
    IF rs_resp-error_code = 'NOT_FOUND' OR rs_resp-error_code = 'NO_STOCK'.
      rs_resp-ok = abap_false.
      RETURN.
    ENDIF.
    IF rs_resp-is_ud_closed = abap_true.
      rs_resp-ok            = abap_false.
      rs_resp-error_code    = 'UD_CLOSED'.
      rs_resp-error_message = |Inspection Lot { rs_resp-inspection_lot } is already released / Usage Decision made.|.
      RETURN.
    ENDIF.

    DATA(lv_lot) = |{ condense( CONV string( iv_prueflos ) ) ALPHA = IN }|.
    DATA: lt_save_items TYPE STANDARD TABLE OF zpp_t_003,
          ls_save_hdr   TYPE zpp_t_002,
          lv_cnt        TYPE i VALUE 0.

    LOOP AT rs_resp-packages ASSIGNING FIELD-SYMBOL(<fs_pkg>).
      DATA(lv_clean) = strip_leading_zeros( <fs_pkg>-package_no ).
      DATA(lv_sel) = abap_false.
      LOOP AT it_selected_pkg INTO DATA(lv_req_pkg).
        IF strip_leading_zeros( lv_req_pkg ) = lv_clean.
          lv_sel = abap_true.
          EXIT.
        ENDIF.
      ENDLOOP.
      <fs_pkg>-is_sampled = lv_sel.
      IF lv_sel = abap_true.
        lv_cnt += 1.
      ENDIF.
      APPEND VALUE zpp_t_003(
        mandant   = sy-mandt
        zprueflos = lv_lot
        zsl       = <fs_pkg>-item_no
        znlenr    = <fs_pkg>-raw_package_no
        zvista    = <fs_pkg>-quantity
        zs_status = COND #( WHEN lv_sel = abap_true THEN 'X' ELSE space )
      ) TO lt_save_items.
    ENDLOOP.

    IF lv_cnt < rs_resp-required_samples.
      rs_resp-ok            = abap_false.
      rs_resp-error_code    = 'INCOMPLETE_SAMPLES'.
      rs_resp-error_message = |Required { rs_resp-required_samples } samples, only { lv_cnt } selected.|.
      RETURN.
    ENDIF.

    ls_save_hdr-mandant        = sy-mandt.
    ls_save_hdr-zprueflos      = lv_lot.
    ls_save_hdr-zwerk          = rs_resp-plant.
    ls_save_hdr-zmatnr         = rs_resp-material.
    ls_save_hdr-zmaktx         = rs_resp-material_desc.
    ls_save_hdr-zcharg         = rs_resp-batch.
    ls_save_hdr-zlgort         = rs_resp-storage_location.
    ls_save_hdr-zlichn         = rs_resp-supplier_batch.
    ls_save_hdr-zherkunft      = rs_resp-insp_lot_origin.
    ls_save_hdr-zherktxt       = rs_resp-insp_lot_orig_text.
    ls_save_hdr-zart           = rs_resp-inspection_type.
    ls_save_hdr-ztotal_pack    = rs_resp-total_packages.
    ls_save_hdr-zsqrt_pack     = rs_resp-required_samples.
    ls_save_hdr-zstatus        = COND #( WHEN iv_status IS NOT INITIAL THEN iv_status ELSE 'SAMPLE PICKED' ).
    ls_save_hdr-zvfdat         = rs_resp-expiry_date.
    ls_save_hdr-zhsdat         = rs_resp-mfg_date.
    ls_save_hdr-zsample_p      = iv_picked_by.
    ls_save_hdr-zsample_p_desc = iv_picked_name.
    ls_save_hdr-zsample_r      = iv_received_by.
    ls_save_hdr-zsample_r_desc = iv_received_name.

    MODIFY zpp_t_002 FROM ls_save_hdr.
    IF lt_save_items IS NOT INITIAL.
      MODIFY zpp_t_003 FROM TABLE lt_save_items.
    ENDIF.

    IF ls_save_hdr-zstatus = 'RELEASED'.
      DATA lt_ret TYPE STANDARD TABLE OF bdcmsgcoll.
      IF lv_lot+0(2) = '04'.
        CALL FUNCTION 'ZINSLOT_004_FM'
          EXPORTING prueflos = lv_lot
          TABLES    message  = lt_ret.
      ELSE.
        CALL FUNCTION 'ZAM_QM_FM'
          EXPORTING iv_prueflos = lv_lot
          TABLES    et_messtab  = lt_ret.
      ENDIF.
    ENDIF.

    COMMIT WORK AND WAIT.
    rs_resp = get_lot_payload( lv_lot ).
    rs_resp-ok = abap_true.
    rs_resp-error_message = |Sample collection saved for Lot { rs_resp-inspection_lot }.|.
  ENDMETHOD.

  METHOD if_http_extension~handle_request.
    DATA(lv_method) = server->request->get_method( ).
    DATA(lv_lot)    = server->request->get_form_field( 'lot' ).
    DATA(lv_action) = server->request->get_form_field( 'action' ).

    server->response->set_header_field( name = 'Content-Type' value = 'application/json; charset=utf-8' ).

    IF lv_method = 'GET'.
      DATA(ls_resp) = get_lot_payload( lv_lot ).
      server->response->set_cdata( /ui2/cl_json=>serialize( data = ls_resp pretty_name = /ui2/cl_json=>pretty_mode-camel_case ) ).
      server->response->set_status( code = 200 reason = 'OK' ).
      RETURN.
    ENDIF.

    IF lv_method = 'POST'.
      DATA(lv_body) = server->request->get_cdata( ).
      TYPES: BEGIN OF ty_post,
               lot           TYPE string,
               status        TYPE string,
               picked_by     TYPE string,
               picked_name   TYPE string,
               received_by   TYPE string,
               received_name TYPE string,
               packages      TYPE string_table,
             END OF ty_post.
      DATA ls_post TYPE ty_post.
      /ui2/cl_json=>deserialize( EXPORTING json = lv_body pretty_name = /ui2/cl_json=>pretty_mode-camel_case CHANGING data = ls_post ).
      IF lv_action = 'save'.
        DATA(ls_save_resp) = save_lot_payload(
          iv_prueflos      = ls_post-lot
          iv_status        = ls_post-status
          iv_picked_by     = ls_post-picked_by
          iv_picked_name   = ls_post-picked_name
          iv_received_by   = ls_post-received_by
          iv_received_name = ls_post-received_name
          it_selected_pkg  = ls_post-packages ).
        server->response->set_cdata( /ui2/cl_json=>serialize( data = ls_save_resp pretty_name = /ui2/cl_json=>pretty_mode-camel_case ) ).
        server->response->set_status( code = 200 reason = 'OK' ).
      ENDIF.
    ENDIF.
  ENDMETHOD.

ENDCLASS.
