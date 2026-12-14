"""Reference semantics for batch-coalesced upserts; not a Snowflake emulator."""
from copy import deepcopy

class CustomerModel:
    def __init__(self):
        self.current = {}
        self.history = []
    def apply(self, rows, boundary):
        latest = {}
        for row in rows:
            key, ver = row['customer_id'], row['source_version']
            if key not in latest or ver > latest[key]['source_version']:
                latest[key] = row
            elif ver == latest[key]['source_version'] and row != latest[key]:
                raise ValueError('conflicting source version')
        for key, row in latest.items():
            old = self.current.get(key)
            if old is not None and row['source_version'] <= old['source_version']:
                continue
            self.current[key] = deepcopy(row)
            attrs = lambda r: {k:v for k,v in r.items() if k != 'source_version'}
            if old is not None and attrs(old) == attrs(row):
                continue
            for hist in self.history:
                if hist['customer_id']==key and hist['is_current']:
                    hist.update(end_time=boundary,is_current=False)
            self.history.append(dict(deepcopy(row),start_time=boundary,end_time=None,is_current=True))
