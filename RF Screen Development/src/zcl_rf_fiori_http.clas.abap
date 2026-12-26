CLASS zcl_rf_fiori_http DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES if_http_extension.

  PRIVATE SECTION.
    TYPES:
      BEGIN OF ty_scan_item,
        scan     TYPE exidv,
        post_qty TYPE string,
      END OF ty_scan_item,
      tt_scan_item TYPE STANDARD TABLE OF ty_scan_item WITH EMPTY KEY,

      BEGIN OF ty_api_req,
        action   TYPE string,
        lgnum    TYPE lgnum,
        doc_type TYPE char3,
        doc_num  TYPE char10,
        item_no  TYPE posnr,
        scan     TYPE exidv,
        post_qty TYPE string,
        scans    TYPE tt_scan_item,
      END OF ty_api_req,

      BEGIN OF ty_bin_row,
        lgtyp TYPE lgtyp,
        lgpla TYPE lgpla,
        lenum TYPE lenum,
        charg TYPE charg_d,
        verme TYPE menge_d,
        meins TYPE meins,
      END OF ty_bin_row,
      tt_bin_row TYPE STANDARD TABLE OF ty_bin_row WITH EMPTY KEY,

      BEGIN OF ty_api_resp,
        ok         TYPE abap_bool,
        message    TYPE string,
        uname      TYPE syuname,
        lgnum      TYPE lgnum,
        header     TYPE zcl_rf_auto_wm_im_transfer=>ty_rf_doc_header,
        items      TYPE zcl_rf_auto_wm_im_transfer=>tt_rf_doc_item,
        hu_info    TYPE zcl_rf_auto_wm_im_transfer=>ty_hu_stock_info,
        post_res   TYPE zcl_rf_auto_wm_im_transfer=>ty_posting_result,
        bins       TYPE tt_bin_row,
      END OF ty_api_resp.

    METHODS handle_api
      IMPORTING
        io_server TYPE REF TO if_http_server.

    METHODS render_fiori_html
      RETURNING
        VALUE(rv_html) TYPE string.

    METHODS get_default_lgnum
      RETURNING
        VALUE(rv_lgnum) TYPE lgnum.
ENDCLASS.



CLASS zcl_rf_fiori_http IMPLEMENTATION.

  METHOD if_http_extension~handle_request.
    DATA(lv_method) = server->request->get_header_field( '~request_method' ).
    DATA(lv_action) = server->request->get_form_field( 'action' ).

    IF lv_method = 'POST' OR lv_action IS NOT INITIAL.
      me->handle_api( io_server = server ).
      RETURN.
    ENDIF.

    server->response->set_header_field( name = 'Content-Type' value = 'text/html; charset=utf-8' ).
    server->response->set_header_field( name = 'Cache-Control' value = 'no-store, no-cache, must-revalidate' ).
    server->response->set_cdata( me->render_fiori_html( ) ).
    server->response->set_status( code = 200 reason = 'OK' ).
  ENDMETHOD.

  METHOD get_default_lgnum.
    GET PARAMETER ID 'LGN' FIELD rv_lgnum.
    IF rv_lgnum IS INITIAL.
      SELECT SINGLE lgnum FROM t320 INTO @rv_lgnum WHERE lgnum = 'W01'.
      IF sy-subrc <> 0.
        rv_lgnum = '100'.
      ENDIF.
    ENDIF.
  ENDMETHOD.

  METHOD handle_api.
    DATA: ls_req  TYPE ty_api_req,
          ls_resp TYPE ty_api_resp.

    ls_resp-uname = sy-uname.
    ls_resp-lgnum = me->get_default_lgnum( ).

    DATA(lv_body) = io_server->request->get_cdata( ).
    IF lv_body IS NOT INITIAL.
      /ui2/cl_json=>deserialize(
        EXPORTING
          json        = lv_body
          pretty_name = /ui2/cl_json=>pretty_mode-low_case
        CHANGING
          data        = ls_req
      ).
    ENDIF.

    DATA(lv_url_action) = io_server->request->get_form_field( 'action' ).
    IF lv_url_action IS NOT INITIAL.
      ls_req-action = lv_url_action.
    ENDIF.

    TRANSLATE ls_req-lgnum TO UPPER CASE.
    TRANSLATE ls_req-doc_type TO UPPER CASE.
    TRANSLATE ls_req-doc_num TO UPPER CASE.
    CONDENSE ls_req-lgnum NO-GAPS.
    CONDENSE ls_req-doc_num NO-GAPS.

    DATA(lo_ctrl) = NEW zcl_rf_auto_wm_im_transfer( ).
    DATA: lt_return TYPE bapiret2_t,
          ls_header TYPE zcl_rf_auto_wm_im_transfer=>ty_rf_doc_header,
          lt_items  TYPE zcl_rf_auto_wm_im_transfer=>tt_rf_doc_item,
          ls_item   TYPE zcl_rf_auto_wm_im_transfer=>ty_rf_doc_item,
          ls_hu     TYPE zcl_rf_auto_wm_im_transfer=>ty_hu_stock_info.

    CASE ls_req-action.
      WHEN 'init'.
        ls_resp-ok = abap_true.
        ls_resp-message = 'Ready'.

      WHEN 'fetch'.
        IF ls_req-lgnum IS INITIAL.
          IF ls_req-doc_type = 'RES' AND ls_req-doc_num IS NOT INITIAL.
            DATA(lv_res_a) = CONV rsnum( |{ ls_req-doc_num ALPHA = IN }| ).
            SELECT SINGLE werks FROM resb INTO @DATA(lv_res_w) WHERE rsnum = @lv_res_a.
            IF sy-subrc = 0 AND lv_res_w IS NOT INITIAL.
              SELECT SINGLE lgnum FROM t320 INTO @ls_req-lgnum WHERE werks = @lv_res_w.
            ENDIF.
          ENDIF.
        ENDIF.
        IF ls_req-lgnum IS INITIAL.
          ls_req-lgnum = ls_resp-lgnum.
        ENDIF.

        lo_ctrl->get_document_details(
          EXPORTING
            iv_lgnum    = ls_req-lgnum
            iv_doc_type = COND #( WHEN ls_req-doc_type IS INITIAL THEN 'RES' ELSE ls_req-doc_type )
            iv_doc_num  = ls_req-doc_num
          IMPORTING
            es_header   = ls_header
            et_items    = lt_items
            et_return   = lt_return
        ).

        READ TABLE lt_return INTO DATA(ls_err) WITH KEY type = 'E'.
        IF sy-subrc = 0.
          ls_resp-ok      = abap_false.
          ls_resp-message = ls_err-message.
        ELSEIF lt_items IS INITIAL.
          ls_resp-ok      = abap_false.
          ls_resp-message = |No open items found for { ls_req-doc_num }|.
        ELSE.
          ls_resp-ok      = abap_true.
          ls_resp-lgnum   = ls_header-lgnum.
          ls_resp-header  = ls_header.
          ls_resp-items   = lt_items.
          ls_resp-message = |Loaded { lines( lt_items ) } open item(s)|.
        ENDIF.

      WHEN 'validate'.
        lo_ctrl->get_document_details(
          EXPORTING
            iv_lgnum    = ls_req-lgnum
            iv_doc_type = ls_req-doc_type
            iv_doc_num  = ls_req-doc_num
          IMPORTING
            es_header   = ls_header
            et_items    = lt_items
            et_return   = lt_return
        ).

        READ TABLE lt_items INTO ls_item WITH KEY item_no = ls_req-item_no.
        IF sy-subrc <> 0.
          READ TABLE lt_items INTO ls_item INDEX 1.
        ENDIF.

        IF ls_item IS INITIAL.
          ls_resp-ok      = abap_false.
          ls_resp-message = 'Document or item not found or already closed'.
        ELSE.
          lo_ctrl->validate_hu_and_stock(
            EXPORTING
              iv_lgnum   = ls_header-lgnum
              iv_exidv   = ls_req-scan
              iv_matnr   = ls_item-matnr
              iv_werks   = ls_header-werks
              iv_lgort   = ls_header-lgort
              iv_charg   = ls_item-charg
              iv_req_qty = ls_item-open_qty
              iv_doc_num = ls_header-doc_num
            IMPORTING
              es_hu_info = ls_hu
              et_return  = lt_return
          ).
          READ TABLE lt_return INTO DATA(ls_verr) WITH KEY type = 'E'.
          IF sy-subrc = 0 OR ls_hu-is_valid = abap_false.
            ls_resp-ok      = abap_false.
            ls_resp-message = COND #( WHEN ls_verr-message IS NOT INITIAL THEN ls_verr-message ELSE 'Validation failed' ).
          ELSE.
            ls_resp-ok      = abap_true.
            ls_resp-header  = ls_header.
            ls_resp-items   = lt_items.
            ls_resp-hu_info = ls_hu.
            ls_resp-message = 'HU/SU validated. Ready to post.'.
          ENDIF.
        ENDIF.

      WHEN 'post'.
        DATA: lt_scans TYPE tt_scan_item.
        lt_scans = ls_req-scans.
        IF lt_scans IS INITIAL AND ls_req-scan IS NOT INITIAL.
          APPEND VALUE ty_scan_item( scan = ls_req-scan post_qty = ls_req-post_qty ) TO lt_scans.
        ENDIF.

        IF lt_scans IS INITIAL.
          ls_resp-ok      = abap_false.
          ls_resp-message = 'Please scan at least one SU or HU'.
        ELSE.
          DATA: lv_ok_cnt   TYPE i VALUE 0,
                lv_fail_msg TYPE string,
                lt_summary  TYPE string_table.

          LOOP AT lt_scans INTO DATA(ls_scan_req).
            CLEAR: ls_header, lt_items, ls_item, ls_hu, lt_return.
            lo_ctrl->get_document_details(
              EXPORTING
                iv_lgnum    = ls_req-lgnum
                iv_doc_type = ls_req-doc_type
                iv_doc_num  = ls_req-doc_num
              IMPORTING
                es_header   = ls_header
                et_items    = lt_items
                et_return   = lt_return
            ).
            READ TABLE lt_items INTO ls_item WITH KEY item_no = ls_req-item_no.
            IF sy-subrc <> 0.
              READ TABLE lt_items INTO ls_item INDEX 1.
            ENDIF.

            IF ls_item IS INITIAL.
              lv_fail_msg = |SU { ls_scan_req-scan }: Item already closed or not found|.
              EXIT.
            ENDIF.

            lo_ctrl->validate_hu_and_stock(
              EXPORTING
                iv_lgnum   = ls_header-lgnum
                iv_exidv   = ls_scan_req-scan
                iv_matnr   = ls_item-matnr
                iv_werks   = ls_header-werks
                iv_lgort   = ls_header-lgort
                iv_charg   = ls_item-charg
                iv_req_qty = ls_item-open_qty
                iv_doc_num = ls_header-doc_num
              IMPORTING
                es_hu_info = ls_hu
                et_return  = lt_return
            ).
            READ TABLE lt_return INTO DATA(ls_perr) WITH KEY type = 'E'.
            IF sy-subrc = 0 OR ls_hu-is_valid = abap_false.
              lv_fail_msg = COND #(
                WHEN ls_perr-message IS NOT INITIAL THEN |SU { ls_scan_req-scan }: { ls_perr-message }|
                ELSE |SU { ls_scan_req-scan }: Validation failed|
              ).
              EXIT.
            ENDIF.

            DATA: lv_pqty TYPE menge_d,
                  lv_pstr TYPE string.
            lv_pstr = ls_scan_req-post_qty.
            REPLACE ALL OCCURRENCES OF ',' IN lv_pstr WITH '.'.
            CONDENSE lv_pstr NO-GAPS.
            IF lv_pstr IS NOT INITIAL.
              TRY.
                  lv_pqty = lv_pstr.
                CATCH cx_root.
                  lv_pqty = ls_hu-menge.
              ENDTRY.
            ELSE.
              lv_pqty = ls_hu-menge.
            ENDIF.
            IF lv_pqty > ls_item-open_qty.
              lv_pqty = ls_item-open_qty.
            ENDIF.
            IF lv_pqty > ls_hu-menge.
              lv_pqty = ls_hu-menge.
            ENDIF.

            IF lv_pqty <= 0.
              lv_fail_msg = |SU { ls_scan_req-scan }: Posting quantity must be > 0|.
              EXIT.
            ENDIF.

            DATA(ls_post_res) = lo_ctrl->execute_single_step_posting(
              is_header   = ls_header
              is_item     = ls_item
              is_hu_info  = ls_hu
              iv_post_qty = lv_pqty
            ).
            ls_resp-post_res = ls_post_res.
            IF ls_post_res-success = abap_true.
              lv_ok_cnt = lv_ok_cnt + 1.
              APPEND |MIGO { ls_post_res-mblnr }/TO { ls_post_res-tanum }| TO lt_summary.
            ELSE.
              lv_fail_msg = |SU { ls_scan_req-scan }: { ls_post_res-rf_message }|.
              EXIT.
            ENDIF.
          ENDLOOP.

          IF lv_fail_msg IS NOT INITIAL.
            ls_resp-ok = abap_false.
            IF lv_ok_cnt > 0.
              DATA(lv_done_str) = concat_lines_of( table = lt_summary sep = ', ' ).
              ls_resp-message = |Posted { lv_ok_cnt } ({ lv_done_str }), stopped: { lv_fail_msg }|.
            ELSE.
              ls_resp-message = lv_fail_msg.
            ENDIF.
          ELSE.
            ls_resp-ok = abap_true.
            DATA(lv_all_str) = concat_lines_of( table = lt_summary sep = ', ' ).
            ls_resp-message = |Posted { lv_ok_cnt } SU(s): { lv_all_str } (TO Confirmed)|.
          ENDIF.
        ENDIF.

      WHEN 'bins'.
        lo_ctrl->get_document_details(
          EXPORTING
            iv_lgnum    = ls_req-lgnum
            iv_doc_type = ls_req-doc_type
            iv_doc_num  = ls_req-doc_num
          IMPORTING
            es_header   = ls_header
            et_items    = lt_items
            et_return   = lt_return
        ).
        READ TABLE lt_items INTO ls_item WITH KEY item_no = ls_req-item_no.
        IF sy-subrc <> 0.
          READ TABLE lt_items INTO ls_item INDEX 1.
        ENDIF.
        IF ls_item IS NOT INITIAL.
          SELECT lgtyp, lgpla, lenum, charg, verme, meins
            FROM lqua
            INTO TABLE @ls_resp-bins
            UP TO 20 ROWS
            WHERE lgnum = @ls_header-lgnum
              AND matnr = @ls_item-matnr
              AND werks = @ls_header-werks
              AND lgort = @ls_header-lgort
              AND verme > 0
              AND skzua = @space
              AND skzue = @space
              AND lgtyp NOT LIKE '9%'
            ORDER BY verme DESCENDING.
          ls_resp-ok      = abap_true.
          ls_resp-message = |Found { lines( ls_resp-bins ) } available bin(s)|.
        ELSE.
          ls_resp-ok      = abap_false.
          ls_resp-message = 'No active item selected'.
        ENDIF.

      WHEN OTHERS.
        ls_resp-ok      = abap_false.
        ls_resp-message = |Unknown action: { ls_req-action }|.
    ENDCASE.

    DATA(lv_json_out) = /ui2/cl_json=>serialize(
      data        = ls_resp
      pretty_name = /ui2/cl_json=>pretty_mode-low_case
    ).

    io_server->response->set_header_field( name = 'Content-Type' value = 'application/json; charset=utf-8' ).
    io_server->response->set_header_field( name = 'Cache-Control' value = 'no-store' ).
    io_server->response->set_cdata( lv_json_out ).
    io_server->response->set_status( code = 200 reason = 'OK' ).
  ENDMETHOD.

  METHOD render_fiori_html.
    DATA: lt_h TYPE string_table.

    APPEND '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">' TO lt_h.
    APPEND '<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">' TO lt_h.
    APPEND '<title>ZRF01 - RF Stock Transfer (Fiori)</title><style>' TO lt_h.
    APPEND ':root{--bg:#f5f6f7;--card:#fff;--shell:#fff;--text:#1d2d3e;--mut:#556b82;' TO lt_h.
    APPEND '--pri:#0064d9;--prih:#0053b8;--pril:#ebf5ff;--bdr:#d9e0e6;--ok:#188918;' TO lt_h.
    APPEND '--okbg:#f5fae5;--err:#aa0808;--errbg:#ffebeb;--wrn:#b44d00;--wrnbg:#fff8d6;' TO lt_h.
    APPEND '--shd:0 0 2px rgba(34,53,72,.12),0 2px 8px rgba(34,53,72,.08);}' TO lt_h.
    APPEND '*{box-sizing:border-box;margin:0;padding:0}' TO lt_h.
    APPEND 'body{font-family:"72",-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;' TO lt_h.
    APPEND 'background:var(--bg);color:var(--text);min-height:100vh;padding-bottom:84px}' TO lt_h.
    APPEND '.shell{position:sticky;top:0;z-index:20;height:48px;background:var(--shell);' TO lt_h.
    APPEND 'border-bottom:1px solid var(--bdr);display:flex;align-items:center;justify-content:space-between;padding:0 14px}' TO lt_h.
    APPEND '.shell-l{display:flex;align-items:center;gap:10px}.sap-tag{background:#0064d9;color:#fff;' TO lt_h.
    APPEND 'font-weight:700;font-size:12px;padding:4px 8px;border-radius:6px;letter-spacing:.3px}' TO lt_h.
    APPEND '.shell-t{font-size:15px;font-weight:700;color:var(--text)}.shell-r{display:flex;align-items:center;gap:8px}' TO lt_h.
    APPEND '.chip{font-size:12px;font-weight:600;color:var(--mut);background:#eff2f5;padding:4px 9px;border-radius:999px}' TO lt_h.
    APPEND '.wrap{max-width:560px;margin:14px auto;padding:0 12px}' TO lt_h.
    APPEND '.card{background:var(--card);border-radius:12px;box-shadow:var(--shd);padding:14px;margin-bottom:12px;border:1px solid #e7ecf0}' TO lt_h.
    APPEND '.card-hd{display:flex;justify-content:space-between;align-items:center;margin-bottom:10px}' TO lt_h.
    APPEND '.card-ti{font-size:15px;font-weight:700}.badge{font-size:11px;font-weight:700;padding:3px 8px;border-radius:6px}' TO lt_h.
    APPEND '.b-blue{background:var(--pril);color:var(--pri)}.b-ok{background:var(--okbg);color:var(--ok)}' TO lt_h.
    APPEND '.fld{margin-bottom:10px}.lbl{display:block;font-size:12px;font-weight:600;color:var(--mut);margin-bottom:4px}' TO lt_h.
    APPEND '.inp{width:100%;height:42px;padding:0 12px;border:1px solid #89919a;border-radius:8px;font-size:15px;' TO lt_h.
    APPEND 'font-weight:600;background:#fff;color:var(--text);transition:border-color .15s,box-shadow .15s}' TO lt_h.
    APPEND '.inp:focus{outline:none;border-color:var(--pri);box-shadow:0 0 0 2px rgba(0,100,217,.18)}' TO lt_h.
    APPEND '.scan-inp{border:2px solid var(--pri);background:#fafcff;font-family:ui-monospace,Menlo,monospace;font-size:16px}' TO lt_h.
    APPEND '.seg{display:grid;grid-template-columns:1fr 1fr;background:#eff2f5;padding:3px;border-radius:8px;gap:3px}' TO lt_h.
    APPEND '.seg button{border:none;background:transparent;padding:8px;border-radius:6px;font-size:13px;font-weight:600;' TO lt_h.
    APPEND 'color:var(--mut);cursor:pointer}.seg button.on{background:#fff;color:var(--pri);box-shadow:0 1px 3px rgba(0,0,0,.1)}' TO lt_h.
    APPEND '.kpis{display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-top:8px}' TO lt_h.
    APPEND '.kpi{background:#f7f9fb;border:1px solid #e5eaef;border-radius:8px;padding:8px;text-align:center}' TO lt_h.
    APPEND '.kpi-v{font-size:17px;font-weight:700;color:var(--text)}.kpi-l{font-size:11px;color:var(--mut)}' TO lt_h.
    APPEND '.kv-grid{display:grid;grid-template-columns:1fr 1fr;gap:8px;font-size:13px;margin-top:8px}' TO lt_h.
    APPEND '.kv{background:#f8fafc;border-radius:8px;padding:8px 10px;border:1px solid #edf1f5}' TO lt_h.
    APPEND '.kv span{display:block;font-size:11px;color:var(--mut)}.kv strong{font-size:13px;color:var(--text);word-break:break-all}' TO lt_h.
    APPEND '.msg{display:none;padding:10px 12px;border-radius:8px;font-size:13px;font-weight:600;margin-bottom:10px;border-left:4px solid;word-break:break-word;white-space:pre-wrap}' TO lt_h.
    APPEND '.msg.show{display:block}.msg.ok{background:var(--okbg);color:var(--ok);border-color:var(--ok)}' TO lt_h.
    APPEND '.msg.err{background:var(--errbg);color:var(--err);border-color:var(--err)}' TO lt_h.
    APPEND '.msg.info{background:var(--pril);color:var(--pri);border-color:var(--pri)}' TO lt_h.
    APPEND '.btn{height:40px;padding:0 14px;border-radius:8px;border:1px solid transparent;font-size:14px;' TO lt_h.
    APPEND 'font-weight:600;cursor:pointer;display:inline-flex;align-items:center;justify-content:center;gap:6px}' TO lt_h.
    APPEND '.btn-pri{background:var(--pri);color:#fff}.btn-pri:hover{background:var(--prih)}' TO lt_h.
    APPEND '.btn-pri:disabled{background:#b0c4de;cursor:not-allowed}' TO lt_h.
    APPEND '.btn-ok{background:var(--ok);color:#fff}.btn-ok:disabled{background:#a3cfa3;cursor:not-allowed}' TO lt_h.
    APPEND '.btn-ghost{background:#fff;border-color:#bcc5ce;color:var(--text)}.btn-ghost:hover{background:#f0f3f6}' TO lt_h.
    APPEND '.btn-row{display:flex;gap:8px;flex-wrap:wrap;margin-top:8px}.btn-row .btn{flex:1}' TO lt_h.
    APPEND '.footer{position:fixed;bottom:0;left:0;right:0;z-index:20;background:rgba(255,255,255,.96);' TO lt_h.
    APPEND 'backdrop-filter:blur(8px);border-top:1px solid var(--bdr);padding:10px 12px}' TO lt_h.
    APPEND '.footer-in{max-width:560px;margin:0 auto;display:flex;gap:8px}' TO lt_h.
    APPEND '.modal{display:none;position:fixed;inset:0;z-index:50;background:rgba(29,45,62,.45);align-items:center;justify-content:center;padding:14px}' TO lt_h.
    APPEND '.modal.show{display:flex}.modal-box{background:#fff;border-radius:12px;width:100%;max-width:480px;max-height:80vh;overflow:auto;padding:16px}' TO lt_h.
    APPEND 'table{width:100%;border-collapse:collapse;font-size:12px;margin-top:8px}' TO lt_h.
    APPEND 'th,td{text-align:left;padding:7px 6px;border-bottom:1px solid #e7ecf0}th{color:var(--mut);font-weight:700}' TO lt_h.
    APPEND '.hide{display:none}</style></head><body>' TO lt_h.

    " Shell Bar
    APPEND '<header class="shell"><div class="shell-l"><span class="sap-tag">SAP Fiori</span>' TO lt_h.
    APPEND '<span class="shell-t">ZRF01 &bull; Stock Transfer</span></div>' TO lt_h.
    APPEND '<div class="shell-r"><span class="chip" id="hdrUser">...</span>' TO lt_h.
    APPEND '<a class="btn btn-ghost" style="height:30px;font-size:12px;padding:0 10px;text-decoration:none" ' TO lt_h.
    APPEND 'href="/sap/bc/gui/sap/its/webgui?sap-client=220&~transaction=ZRF01&sap-theme=sap_horizon">WebGUI</a>' TO lt_h.
    APPEND '</div></header><main class="wrap">' TO lt_h.

    APPEND '<div id="msgBox" class="msg"></div>' TO lt_h.

    " View 1: Selection Screen
    APPEND '<section id="v1" class="card"><div class="card-hd"><span class="card-ti">Select Document</span>' TO lt_h.
    APPEND '<span class="badge b-blue">Step 1 / 2</span></div>' TO lt_h.
    APPEND '<div class="fld"><label class="lbl" for="inLgnum">Warehouse Number</label>' TO lt_h.
    APPEND '<input id="inLgnum" class="inp" maxlength="3" placeholder="e.g. W01" style="text-transform:uppercase"></div>' TO lt_h.
    APPEND '<div class="fld"><label class="lbl">Document Type</label><div class="seg">' TO lt_h.
    APPEND '<button type="button" id="segRes" class="on" onclick="setType(''RES'')">Reservation (RES)</button>' TO lt_h.
    APPEND '<button type="button" id="segTr" onclick="setType(''TR'')">Transfer Req (TR)</button></div></div>' TO lt_h.
    APPEND '<div class="fld"><label class="lbl" for="inDoc">Scan Reservation / TR Number</label>' TO lt_h.
    APPEND '<input id="inDoc" class="inp scan-inp" maxlength="10" autocomplete="off" placeholder="Scan or enter number..."></div>' TO lt_h.
    APPEND '<div class="btn-row"><button type="button" class="btn btn-pri" onclick="fetchDoc()">Load Items</button>' TO lt_h.
    APPEND '<button type="button" class="btn btn-ghost" onclick="clearV1()">Clear</button></div></section>' TO lt_h.

    " View 2: Scan & Post Screen
    APPEND '<section id="v2" class="hide">' TO lt_h.
    APPEND '<div class="card"><div class="card-hd"><span class="card-ti" id="oDocHdr">RES #</span>' TO lt_h.
    APPEND '<span class="badge b-blue" id="oItmIdx">Item 1/1</span></div>' TO lt_h.
    APPEND '<div style="font-size:15px;font-weight:700;color:var(--pri)" id="oMatnr">-</div>' TO lt_h.
    APPEND '<div style="font-size:13px;color:var(--mut);margin-top:2px" id="oMaktx">-</div>' TO lt_h.
    APPEND '<div style="font-size:12px;color:var(--mut);margin-top:4px" id="oOrg">-</div>' TO lt_h.
    APPEND '<div class="kpis"><div class="kpi"><div class="kpi-v" id="oTgt">0</div><div class="kpi-l">Target</div></div>' TO lt_h.
    APPEND '<div class="kpi"><div class="kpi-v" id="oPick">0</div><div class="kpi-l">Transferred</div></div>' TO lt_h.
    APPEND '<div class="kpi"><div class="kpi-v" style="color:var(--pri)" id="oOpen">0</div><div class="kpi-l">Open</div></div></div></div>' TO lt_h.

    APPEND '<div class="card"><div class="card-hd"><span class="card-ti">Scan HU / SU / Batch</span>' TO lt_h.
    APPEND '<span class="badge b-ok" id="oScanState">Waiting</span></div>' TO lt_h.
    APPEND '<div class="fld"><input id="inScan" class="inp scan-inp" maxlength="20" autocomplete="off" ' TO lt_h.
    APPEND 'placeholder="Scan SU or HU barcode and press Enter..."></div>' TO lt_h.
    APPEND '<div class="btn-row"><button type="button" class="btn btn-pri" onclick="validateScan()">Validate Scan</button>' TO lt_h.
    APPEND '<button type="button" class="btn btn-ghost" onclick="clearScan()">Clear Scan</button></div>' TO lt_h.

    APPEND '<div class="kv-grid">' TO lt_h.
    APPEND '<div class="kv"><span>Storage Unit (SU)</span><strong id="dSu">-</strong></div>' TO lt_h.
    APPEND '<div class="kv"><span>Source Bin</span><strong id="dBin">-</strong></div>' TO lt_h.
    APPEND '<div class="kv"><span>Batch</span><strong id="dBatch">-</strong></div>' TO lt_h.
    APPEND '<div class="kv"><span>Serials</span><strong id="dSer">0</strong></div></div>' TO lt_h.

    APPEND '<div class="fld" style="margin-top:10px;margin-bottom:0"><label class="lbl" for="inQty">Last Scan Qty</label>' TO lt_h.
    APPEND '<input id="inQty" class="inp" type="number" step="any" min="0" onchange="updateLastQty()"></div>' TO lt_h.
    APPEND '<div id="scanListBox" class="hide" style="margin-top:12px;border-top:1px solid #e7ecf0;padding-top:10px">' TO lt_h.
    APPEND '<div class="card-hd" style="margin-bottom:6px"><span class="lbl" style="margin:0">SCANNED SU LIST</span>' TO lt_h.
    APPEND '<span class="badge b-blue" id="oScanCnt">0 SU</span></div>' TO lt_h.
    APPEND '<div id="scanList"></div></div></div>' TO lt_h.

    APPEND '<div class="btn-row" style="margin-bottom:12px">' TO lt_h.
    APPEND '<button type="button" class="btn btn-ghost" id="btnNext" onclick="nextItem()">Next Open Item</button>' TO lt_h.
    APPEND '<button type="button" class="btn btn-ghost" onclick="showBins()">Available Bins</button>' TO lt_h.
    APPEND '<button type="button" class="btn btn-ghost" onclick="showSerials()">Serials</button></div></section></main>' TO lt_h.

    APPEND '<footer id="f2" class="footer hide"><div class="footer-in">' TO lt_h.
    APPEND '<button type="button" class="btn btn-ghost" style="flex:0 0 90px" onclick="goBack()">Back</button>' TO lt_h.
    APPEND '<button type="button" class="btn btn-ok" id="btnPost" style="flex:1" onclick="postTransfer()" disabled>' TO lt_h.
    APPEND 'Post Transfer &amp; Auto Confirm TO</button></div></footer>' TO lt_h.

    APPEND '<div id="dlg" class="modal" onclick="if(event.target===this)closeDlg()">' TO lt_h.
    APPEND '<div class="modal-box"><div class="card-hd"><span class="card-ti" id="dlgTitle">Details</span>' TO lt_h.
    APPEND '<button type="button" class="btn btn-ghost" style="height:30px;padding:0 10px" onclick="closeDlg()">Close</button></div>' TO lt_h.
    APPEND '<div id="dlgBody"></div></div></div>' TO lt_h.

    " JavaScript controller
    APPEND '<script>const API=location.pathname;let st={type:"RES",hdr:null,items:[],idx:0,hu:null,scans:[]};' TO lt_h.
    APPEND 'const $=id=>document.getElementById(id);' TO lt_h.
    APPEND 'const normId=s=>(s||"").trim().replace(/^0+/,"").toUpperCase();' TO lt_h.
    APPEND 'function showMsg(txt,cls){const m=$("msgBox");m.textContent=txt||"";m.className="msg"+(txt?" show "+(cls||"info"):"");}' TO lt_h.
    APPEND 'function setType(t){st.type=t;$("segRes").className=t==="RES"?"on":"";$("segTr").className=t==="TR"?"on":"";}' TO lt_h.
    APPEND 'async function api(p){const r=await fetch(API+"?action="+encodeURIComponent(p.action),' TO lt_h.
    APPEND '{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(p)});return r.json();}' TO lt_h.
    APPEND 'async function init(){const q=new URLSearchParams(location.search);const res=await api({action:"init"});' TO lt_h.
    APPEND '$("hdrUser").textContent=res.uname||"SAP";$("inLgnum").value=(q.get("wh")||res.lgnum||"W01").toUpperCase();' TO lt_h.
    APPEND 'if(q.get("type"))setType(q.get("type").toUpperCase());if(q.get("doc")){$("inDoc").value=q.get("doc");await fetchDoc();}' TO lt_h.
    APPEND 'else $("inDoc").focus();}' TO lt_h.
    APPEND 'function clearV1(){$("inDoc").value="";showMsg("");$("inDoc").focus();}' TO lt_h.
    APPEND 'async function fetchDoc(){const doc=$("inDoc").value.trim();const lgnum=$("inLgnum").value.trim().toUpperCase();' TO lt_h.
    APPEND 'if(!doc){showMsg("Enter Reservation or TR number","err");$("inDoc").focus();return;}' TO lt_h.
    APPEND 'showMsg("Loading document...","info");const r=await api({action:"fetch",lgnum,doc_type:st.type,doc_num:doc});' TO lt_h.
    APPEND 'if(!r.ok){showMsg(r.message,"err");return;}' TO lt_h.
    APPEND 'st.hdr=r.header;st.items=r.items||[];st.idx=0;st.hu=null;st.scans=[];$("inLgnum").value=r.header.lgnum;' TO lt_h.
    APPEND '$("v1").className="hide";$("v2").className="";$("f2").className="footer";renderItem();showMsg(r.message,"ok");$("inScan").focus();}' TO lt_h.
    APPEND 'function renderItem(){const it=st.items[st.idx];if(!it)return;' TO lt_h.
    APPEND '$("oDocHdr").textContent=st.hdr.doc_type+" #"+st.hdr.doc_num.replace(/^0+/,"")+" (Whse "+st.hdr.lgnum+")";' TO lt_h.
    APPEND '$("oItmIdx").textContent="Item "+(st.idx+1)+" / "+st.items.length;' TO lt_h.
    APPEND '$("oMatnr").textContent=it.matnr.replace(/^0+/,"");$("oMaktx").textContent=it.maktx||"";' TO lt_h.
    APPEND '$("oOrg").textContent="Plant "+st.hdr.werks+" | SLoc "+st.hdr.lgort+" | Mvt "+st.hdr.bwart;' TO lt_h.
    APPEND '$("oTgt").textContent=Number(it.target_qty).toFixed(3)+" "+it.meins;' TO lt_h.
    APPEND '$("oPick").textContent=Number(it.picked_qty).toFixed(3);$("oOpen").textContent=Number(it.open_qty).toFixed(3);' TO lt_h.
    APPEND 'const openOthers=st.items.some((x,i)=>i!==st.idx&&Number(x.open_qty)>0);$("btnNext").disabled=!openOthers;clearScan(true);}' TO lt_h.
    APPEND 'function renderScanList(){const it=st.items[st.idx];const qSum=st.scans.reduce((a,x)=>a+Number(x.post_qty||0),0);' TO lt_h.
    APPEND 'if(it){const rem=Math.max(0,Number(it.open_qty)-qSum);$("oOpen").textContent=rem.toFixed(3);}' TO lt_h.
    APPEND 'if(!st.scans.length){$("scanListBox").className="hide";$("scanList").innerHTML="";$("btnPost").disabled=true;' TO lt_h.
    APPEND '$("oScanCnt").textContent="0 SU";return;}' TO lt_h.
    APPEND '$("scanListBox").className="";$("oScanCnt").textContent=st.scans.length+" SU ("+qSum.toFixed(3)+")";$("btnPost").disabled=false;' TO lt_h.
    APPEND 'let h="<table><tr><th>SU / HU</th><th>Bin</th><th>Serial</th><th>Qty</th><th></th></tr>";' TO lt_h.
    APPEND 'st.scans.forEach((x,i)=>{const s=(x.serials||[]).join(",");' TO lt_h.
    APPEND 'h+=`<tr><td><strong>${x.dispId}</strong></td><td>${x.lgtyp}/${x.lgpla}</td><td>${s||"-"}</td>' TO lt_h.
    APPEND '<td>${Number(x.post_qty).toFixed(3)}</td>' TO lt_h.
    APPEND '<td><a href="#" onclick="removeScan(${i});return false" style="color:#aa0808;font-weight:700">X</a></td></tr>`;});' TO lt_h.
    APPEND '$("scanList").innerHTML=h+"</table>";}' TO lt_h.
    APPEND 'function removeScan(i){st.scans.splice(i,1);if(!st.scans.length){st.hu=null;$("oScanState").textContent="Waiting";' TO lt_h.
    APPEND '$("oScanState").className="badge b-blue";}renderScanList();$("inScan").focus();}' TO lt_h.
    APPEND 'function clearScan(keepMsg){st.hu=null;st.scans=[];$("inScan").value="";$("dSu").textContent="-";$("dBin").textContent="-";' TO lt_h.
    APPEND '$("dBatch").textContent="-";$("dSer").textContent="0";$("inQty").value="";$("btnPost").disabled=true;' TO lt_h.
    APPEND '$("oScanState").textContent="Waiting";$("oScanState").className="badge b-blue";renderScanList();if(!keepMsg)showMsg("");$("inScan").focus();}' TO lt_h.
    APPEND 'function updateLastQty(){if(!st.scans.length)return;const last=st.scans[st.scans.length-1];const it=st.items[st.idx];' TO lt_h.
    APPEND 'const prevSum=st.scans.slice(0,-1).reduce((a,x)=>a+Number(x.post_qty||0),0);const maxOpen=Math.max(0,Number(it.open_qty)-prevSum);' TO lt_h.
    APPEND 'let v=Number($("inQty").value||0);if(v<=0)v=Number(last.menge);v=Math.min(v,Number(last.menge),maxOpen);' TO lt_h.
    APPEND 'last.post_qty=v;$("inQty").value=v;renderScanList();}' TO lt_h.
    APPEND 'async function validateScan(){const scan=$("inScan").value.trim();const it=st.items[st.idx];if(!scan||!it){showMsg("Scan SU or HU barcode","err");return;}' TO lt_h.
    APPEND 'const nIn=normId(scan);if(st.scans.some(x=>normId(x.lenum)===nIn||normId(x.exidv)===nIn||x.dispId===nIn)){' TO lt_h.
    APPEND 'showMsg("HU or SU is already scan","err");$("inScan").value="";$("inScan").focus();return;}' TO lt_h.
    APPEND 'const qSum=st.scans.reduce((a,x)=>a+Number(x.post_qty||0),0);const remOpen=Number(it.open_qty)-qSum;' TO lt_h.
    APPEND 'if(remOpen<=0){showMsg("Required qty already scanned. Press Post.","err");$("inScan").value="";$("inScan").focus();return;}' TO lt_h.
    APPEND 'showMsg("Validating SU/HU...","info");const r=await api({action:"validate",lgnum:st.hdr.lgnum,doc_type:st.hdr.doc_type,' TO lt_h.
    APPEND 'doc_num:st.hdr.doc_num,item_no:it.item_no,scan});if(!r.ok){$("inScan").select();showMsg(r.message,"err");return;}' TO lt_h.
    APPEND 'const hu=r.hu_info;const nSu=normId(hu.lenum);const nHu=normId(hu.exidv);' TO lt_h.
    APPEND 'if(st.scans.some(x=>(nSu&&normId(x.lenum)===nSu)||(nHu&&normId(x.exidv)===nHu))){' TO lt_h.
    APPEND 'showMsg("HU or SU is already scan","err");$("inScan").value="";$("inScan").focus();return;}' TO lt_h.
    APPEND 'st.hu=hu;const q=Math.min(Number(hu.menge),remOpen);const dispId=(hu.lenum||hu.exidv||"-").replace(/^0+/,"");' TO lt_h.
    APPEND 'st.scans.push({scan:hu.lenum||hu.exidv,dispId,lenum:hu.lenum,exidv:hu.exidv,lgtyp:hu.lgtyp||"-",lgpla:hu.lgpla||"-",' TO lt_h.
    APPEND 'charg:hu.charg||"",serials:hu.serials||[],menge:Number(hu.menge),post_qty:q});' TO lt_h.
    APPEND '$("dSu").textContent=dispId;$("dBin").textContent=(hu.lgtyp||"-")+" / "+(hu.lgpla||"-");$("dBatch").textContent=hu.charg||"-";' TO lt_h.
    APPEND 'const sers=hu.serials||[];$("dSer").textContent=sers.length===1?sers[0]:sers.length;$("inQty").value=q;' TO lt_h.
    APPEND '$("inScan").value="";$("inScan").focus();$("oScanState").textContent=st.scans.length+" Scanned";$("oScanState").className="badge b-ok";' TO lt_h.
    APPEND 'renderScanList();showMsg("SU "+dispId+" added ("+st.scans.length+" scanned). Scan next or Post.","ok");}' TO lt_h.
    APPEND 'async function postTransfer(){const it=st.items[st.idx];if(!it||!st.scans.length)return;' TO lt_h.
    APPEND '$("btnPost").disabled=true;showMsg("Posting "+st.scans.length+" SU(s) & Confirming TOs...","info");' TO lt_h.
    APPEND 'const payload=st.scans.map(x=>({scan:x.scan,post_qty:String(x.post_qty)}));' TO lt_h.
    APPEND 'const r=await api({action:"post",lgnum:st.hdr.lgnum,doc_type:st.hdr.doc_type,doc_num:st.hdr.doc_num,' TO lt_h.
    APPEND 'item_no:it.item_no,scans:payload});if(!r.ok){$("btnPost").disabled=false;showMsg(r.message,"err");return;}' TO lt_h.
    APPEND 'goBack(true);$("inDoc").value="";showMsg(r.message,"ok");$("inDoc").focus();}' TO lt_h.
    APPEND 'function nextItem(){const n=st.items.findIndex((x,i)=>i>st.idx&&Number(x.open_qty)>0);' TO lt_h.
    APPEND 'const p=n>=0?n:st.items.findIndex(x=>Number(x.open_qty)>0);if(p>=0){st.idx=p;renderItem();}}' TO lt_h.
    APPEND 'function goBack(keepMsg){$("v2").className="hide";$("f2").className="footer hide";$("v1").className="card";' TO lt_h.
    APPEND 'st.hdr=null;st.items=[];st.hu=null;st.scans=[];if(!keepMsg)showMsg("");$("inDoc").focus();}' TO lt_h.
    APPEND 'function closeDlg(){$("dlg").className="modal";}' TO lt_h.
    APPEND 'async function showBins(){const it=st.items[st.idx];if(!it)return;$("dlgTitle").textContent="Available WM Stock Bins";' TO lt_h.
    APPEND 'const r=await api({action:"bins",lgnum:st.hdr.lgnum,doc_type:st.hdr.doc_type,doc_num:st.hdr.doc_num,item_no:it.item_no});' TO lt_h.
    APPEND 'let h="<table><tr><th>Type/Bin</th><th>SU</th><th>Batch</th><th>Qty</th></tr>";' TO lt_h.
    APPEND '(r.bins||[]).forEach(b=>{const su=(b.lenum||"").replace(/^0+/,"");h+=`<tr><td>${b.lgtyp}/${b.lgpla}</td>' TO lt_h.
    APPEND '<td><a href="#" data-su="${su}" onclick="pickSu(this);return false">${su||"-"}</a></td>' TO lt_h.
    APPEND '<td>${b.charg||"-"}</td><td>${Number(b.verme).toFixed(3)} ${b.meins}</td></tr>`;});' TO lt_h.
    APPEND '$("dlgBody").innerHTML=(r.bins&&r.bins.length)?h+"</table>":"<p>No open WM bins found.</p>";$("dlg").className="modal show";}' TO lt_h.
    APPEND 'function pickSu(a){$("inScan").value=a.dataset.su||"";closeDlg();validateScan();}' TO lt_h.
    APPEND 'function showSerials(){const s=(st.hu&&st.hu.serials)||[];$("dlgTitle").textContent="Serial Numbers ("+s.length+")";' TO lt_h.
    APPEND '$("dlgBody").innerHTML=s.length?"<ul>"+s.map(x=>"<li>"+x+"</li>").join("")+"</ul>":"<p>No serial numbers on scanned HU/SU.</p>";' TO lt_h.
    APPEND '$("dlg").className="modal show";}' TO lt_h.
    APPEND '$("inDoc").addEventListener("keydown",e=>{if(e.key==="Enter"){e.preventDefault();fetchDoc();}});' TO lt_h.
    APPEND '$("inScan").addEventListener("keydown",e=>{if(e.key==="Enter"){e.preventDefault();validateScan();}});' TO lt_h.
    APPEND 'window.addEventListener("load",init);</script></body></html>' TO lt_h.

    rv_html = concat_lines_of( table = lt_h sep = |\n| ).
  ENDMETHOD.

ENDCLASS.
