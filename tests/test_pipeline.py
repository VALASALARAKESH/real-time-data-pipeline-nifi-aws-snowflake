import csv
import tempfile
import unittest
from src.generate_customers import generate
from src.local_model import CustomerModel

class TestPipeline(unittest.TestCase):
    def test_generator(self):
        with tempfile.TemporaryDirectory() as d:
            a,b=generate(d,10,1),generate(d,10,2)
            def read(p):
                with p.open() as f: return list(csv.DictReader(f))
            x,y=read(a),read(b)
            self.assertEqual(len(x),10)
            self.assertEqual([r['customer_id'] for r in x],[r['customer_id'] for r in y])
            self.assertEqual(y[2]['city'],'Denver')
            self.assertEqual(x[0]['first_name'],y[0]['first_name'])
            self.assertNotEqual(a,b)
    def test_history_and_replay(self):
        m=CustomerModel(); a=dict(customer_id=1,source_version=1,city='Austin'); b=dict(a,source_version=2,city='Denver')
        m.apply([a],'t1'); m.apply([b],'t2'); m.apply([b,a],'t3')
        self.assertEqual(len(m.history),2)
        self.assertEqual(m.history[0]['end_time'],'t2')
        self.assertEqual(m.current[1]['city'],'Denver')
        self.assertTrue(m.history[1]['is_current'])
    def test_same_attributes_new_version(self):
        m=CustomerModel(); a=dict(customer_id=1,source_version=1,city='Austin'); m.apply([a],'t1'); m.apply([dict(a,source_version=2)],'t2')
        self.assertEqual(len(m.history),1)
        self.assertEqual(m.current[1]['source_version'],2)
    def test_batch_coalescing(self):
        m=CustomerModel(); m.apply([dict(customer_id=1,source_version=1,city='A'),dict(customer_id=1,source_version=2,city='B')],'t1')
        self.assertEqual(len(m.history),1)
        self.assertEqual(m.current[1]['city'],'B')
    def test_conflicting_version(self):
        m=CustomerModel(); a=dict(customer_id=1,source_version=1,city='A')
        with self.assertRaises(ValueError): m.apply([a,dict(a,city='B')],'t1')

if __name__=='__main__': unittest.main()
