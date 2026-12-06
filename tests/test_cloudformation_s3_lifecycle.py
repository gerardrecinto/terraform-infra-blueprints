import unittest
from pathlib import Path

import yaml
from yaml.nodes import MappingNode, ScalarNode, SequenceNode


class CloudFormationLoader(yaml.SafeLoader):
    pass


def construct_intrinsic(loader, tag_suffix, node):
    if isinstance(node, ScalarNode):
        value = loader.construct_scalar(node)
    elif isinstance(node, SequenceNode):
        value = loader.construct_sequence(node)
    elif isinstance(node, MappingNode):
        value = loader.construct_mapping(node)
    else:
        raise TypeError(f"Unsupported YAML node: {type(node).__name__}")

    key = "Ref" if tag_suffix == "Ref" else f"Fn::{tag_suffix}"
    return {key: value}


CloudFormationLoader.add_multi_constructor("!", construct_intrinsic)


def resolve_if(expression, enabled):
    _, when_enabled, when_disabled = expression["Fn::If"]
    return when_enabled if enabled else when_disabled


class NoncurrentVersionExpirationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        template_path = (
            Path(__file__).parents[1]
            / "AWS/cloudformation/s3-lifecycle-bucket.yaml"
        )
        cls.template = yaml.load(
            template_path.read_text(encoding="utf-8"), Loader=CloudFormationLoader
        )

    def test_expiration_is_disabled_by_default(self):
        parameters = self.template["Parameters"]
        self.assertEqual(parameters["ExpireNoncurrentVersions"]["Default"], "false")
        self.assertEqual(
            parameters["ExpireNoncurrentVersions"]["AllowedValues"], ["true", "false"]
        )
        self.assertEqual(
            self.template["Conditions"]["EnableNoncurrentVersionExpiration"][
                "Fn::Equals"
            ],
            [{"Ref": "ExpireNoncurrentVersions"}, "true"],
        )
        self.assertEqual(
            self._expiration_expression()["Fn::If"][0],
            "EnableNoncurrentVersionExpiration",
        )
        self.assertEqual(
            resolve_if(self._expiration_expression(), enabled=False),
            {"Ref": "AWS::NoValue"},
        )

    def test_expiration_uses_configured_retention_when_enabled(self):
        parameters = self.template["Parameters"]
        self.assertEqual(parameters["ExpireNoncurrentAfterDays"]["Default"], 90)
        self.assertEqual(
            resolve_if(self._expiration_expression(), enabled=True),
            {"NoncurrentDays": {"Ref": "ExpireNoncurrentAfterDays"}},
        )

    def _expiration_expression(self):
        rule = self.template["Resources"]["Bucket"]["Properties"]
        rule = rule["LifecycleConfiguration"]["Rules"][0]
        return rule["NoncurrentVersionExpiration"]


if __name__ == "__main__":
    unittest.main()
