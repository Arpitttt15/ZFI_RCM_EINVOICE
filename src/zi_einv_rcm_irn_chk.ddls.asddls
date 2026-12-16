@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'RCM E-Invoice IRN Record Validation'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_IRN_CHK

  as select from ZI_INVREFNUM as R

    inner join ZI_EINV_RCM_IRN_VER as V
      on  R.Bukrs   = V.Bukrs
      and R.Docno   = V.Docno
      and R.DocYear = V.DocYear
      and R.DocType = V.DocType
      and R.Version = V.LatestVersion

{

  key R.Bukrs,
  key R.Docno,
  key R.DocYear,
  key R.DocType,
  key R.Version,

      count( * ) as IRNRecordCount

}

group by
  R.Bukrs,
  R.Docno,
  R.DocYear,
  R.DocType,
  R.Version
