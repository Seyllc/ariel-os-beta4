"""Generate a rollback-only transport probe for disposable 077. No model scoring."""
import json
from blind_turns import turns

for case, group in turns().items():
    print("begin;")
    print("""do $probe$
    declare x text; y text; k text; a jsonb; r jsonb; e uuid;
    begin
      select access_key into strict x from foundation.connector_issue_key('wf0-transport-x');
      select access_key into strict y from foundation.connector_issue_key('wf0-transport-y');""")
    for index, turn in enumerate(group, 1):
        if turn["role"] != "user":
            continue
        args = dict(source_kind="wf0-chat", source_ref=f"fictional:wf0:{case}:{index}",
                    raw_text=turn["text"], occurred_at=turn["occurred_at"],
                    raw_payload={"synthetic": True})
        payload = json.dumps(dict(fn="foundation.capture_event_internal", args=args),
                             ensure_ascii=False).replace("'", "''")
        actor = "y" if case == "10" and index == 2 else "x"
        print(f"""
      k := {actor};
      a := '{payload}'::jsonb;
      r := public.ariel_os_connector(k,'call',a);
      e := (r#>>'{{result,0,event_id}}')::uuid;
      if r#>>'{{result,0,receipt_status}}' is distinct from 'RECEIVED'
         or r#>>'{{learning_review,event_id}}' is distinct from e::text
         or not exists(select from foundation.event where id=e
           and raw_text=a#>>'{{args,raw_text}}'
           and occurred_at is not distinct from (a#>>'{{args,occurred_at}}')::timestamptz)
      then raise exception 'WF0 capture {case}/{index}'; end if;
      r := public.ariel_os_connector(k,'call',a);
      if r#>>'{{result,0,receipt_status}}' is distinct from 'DUPLICATE'
         or r#>>'{{result,0,event_id}}' is distinct from e::text
      then raise exception 'WF0 replay {case}/{index}'; end if;""")
    print(f"""  raise notice 'WF0 TRANSPORT PASS {case}';
    end $probe$;
    rollback;""")
