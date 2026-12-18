-- Capture the complete 075 connector exposure before applying 076.
create temp table wf0_pre_callable as select fn from foundation.connector_callable();
create temp table wf0_pre_signatures as
select area, foundation.connector_signatures(area) signatures
from foundation.capability;
