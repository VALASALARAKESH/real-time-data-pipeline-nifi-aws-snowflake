"""Generate repeatable synthetic full customer images; publish complete files atomically."""
import argparse
import csv
from pathlib import Path
from uuid import uuid4
from faker import Faker

FIELDS = ['customer_id','first_name','last_name','email','street','city','state','country','source_version']

def generate(directory, count, version, seed=42):
    if count < 1 or version < 1:
        raise ValueError('count and version must be positive')
    directory = Path(directory)
    directory.mkdir(parents=True, exist_ok=True)
    fake = Faker('en_US')
    fake.seed_instance(seed)
    target = directory / f'customer_v{version}_{uuid4().hex}.csv'
    temporary = target.with_suffix('.tmp')
    with temporary.open('w', newline='', encoding='utf-8') as file:
        writer = csv.DictWriter(file, fieldnames=FIELDS)
        writer.writeheader()
        for i in range(1, count+1):
            row = dict(customer_id=i, first_name=fake.first_name(), last_name=fake.last_name(),
                       email=f'customer{i}@example.invalid', street=fake.street_address(),
                       city=fake.city(), state=fake.state(), country='US', source_version=version)
            # Illustrative update to a subset, not a complete regeneration of identities.
            if i % 3 == 0 and version >= 2:
                row['city'] = 'Denver'
            writer.writerow(row)
    temporary.rename(target)
    return target

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', default='workspace/FakeDataset')
    parser.add_argument('--count', type=int, default=10000)
    parser.add_argument('--version', type=int, required=True)
    args = parser.parse_args()
    print(generate(args.output, args.count, args.version))
