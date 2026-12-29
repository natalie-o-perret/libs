"""Small offline regression tests for the CI evidence checks."""
from pathlib import Path
import tempfile
import unittest

from report import read


class Samples(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "samples.tsv"
        self.row = "01\tOne case\tReference\t1,5,4,2,7,3,6\t7,8,9,10,11,12,13\n"

    def test_paired_medians_and_shared_endpoint(self):
        self.path.write_text(self.row)
        point = read(self.path, {"01": "component"})["01"]
        self.assertEqual((point.local, point.other, point.overlap), (4.0, 10.0, True))

    def test_invalid_times_and_counts(self):
        for bad in ["0,1", "-1,1", "inf,1", "nan,1", "", "1", "1,2,3"]:
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.path.write_text(self.row.replace("1,5", bad))
                read(self.path)
        with self.assertRaises(ValueError):
            self.path.write_text(self.row.replace(",6", "").replace(",13", ""))
            read(self.path)

    def test_missing_extra_or_duplicate(self):
        for case in ["", self.row, self.row * 2, self.row + self.row.replace("01", "03")]:
            with self.subTest(case=case), self.assertRaises(ValueError):
                self.path.write_text(case)
                read(self.path, {"01": "first", "02": "second"})


if __name__ == "__main__":
    unittest.main()
