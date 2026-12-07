import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]


class DependabotTerraformPaths(unittest.TestCase):
    def test_every_terraform_directory_is_covered(self):
        config = (ROOT / ".github/dependabot.yml").read_text()
        terraform_block = re.search(
            r'(?ms)^  - package-ecosystem: "terraform"\n(.*?)(?=^  - package-ecosystem:|\Z)', config
        )
        self.assertIsNotNone(terraform_block)
        patterns = re.findall(r'^      - "([^"]+)"$', terraform_block.group(1), re.MULTILINE)
        self.assertTrue(patterns, "Terraform Dependabot entry must list directories")

        terraform_dirs = {
            "/" + str(path.parent.relative_to(ROOT))
            for path in ROOT.rglob("*.tf")
            if ".git" not in path.parts and ".terraform" not in path.parts
        }
        uncovered = sorted(
            directory for directory in terraform_dirs
            if not any(
                re.fullmatch(re.escape(pattern).replace(r"\*", "[^/]*"), directory)
                for pattern in patterns
            )
        )
        self.assertEqual(uncovered, [])


if __name__ == "__main__":
    unittest.main()
