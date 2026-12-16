@AccessControl.authorizationCheck: #NOT_REQUIRED
@EndUserText.label: 'RCM E-Invoice Latest IRN Version'
@Metadata.ignorePropagatedAnnotations: true

define view entity ZI_EINV_RCM_IRN_VER

  as select from ZI_INVREFNUM as R

{

  key R.Bukrs,

  key R.Docno,

  key R.DocYear,

  key R.DocType,

      max( R.Version ) as LatestVersion

}

where
     R.DocType = 'RE'
  or R.DocType = 'VI'
  or R.DocType = 'RR'
  or R.DocType = 'VN'

group by

  R.Bukrs,
  R.Docno,
  R.DocYear,
  R.DocType
