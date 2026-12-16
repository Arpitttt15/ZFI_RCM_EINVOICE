@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'RCM E-Invoice Current IRN Details'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_IRN

  as select from ZI_INVREFNUM as R

    inner join ZI_EINV_RCM_IRN_CHK as C
      on  R.Bukrs   = C.Bukrs
      and R.Docno   = C.Docno
      and R.DocYear = C.DocYear
      and R.DocType = C.DocType
      and R.Version = C.Version

{

  /* Finance Document Keys */

  key R.Bukrs,
  key R.Docno,
  key R.DocYear,
  key R.DocType,

      /* IRN Version */

      R.Version,

      C.IRNRecordCount,

      /* Business Place */

      R.Bupla,

      /* Official Document Number */

      R.Odn,

      R.OdnDate,

      /* Invoice Reference Number */

      R.Irn,

      R.IrnStatus,

      /* Acknowledgment Details */

      R.AckNo,

      R.AckDate,

      /* Cancellation Details */

      R.CancelDate,

      /* Creation Details */

      R.Ernam,

      R.Erdat,

      R.Erzet,

      /* Signed Invoice and QR Code */

      R.SignedInv,

      R.SignedQrcode

}

where
  C.IRNRecordCount = 1
