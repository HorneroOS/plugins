import base64
import hashlib
import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from scripts import sign_catalog, validate_plugins
from scripts.sign_plugin import payload_sha256


def _ed25519_test_keypair_and_sign(seed: bytes, message: bytes) -> tuple[bytes, bytes]:
    """Minimal RFC 8032 Ed25519 signer for deterministic unit-test vectors."""
    h = hashlib.sha512(seed).digest()
    a_bytes = bytearray(h[:32])
    a_bytes[0] &= 248
    a_bytes[31] &= 127
    a_bytes[31] |= 64
    a = int.from_bytes(a_bytes, "little")
    pub = sign_catalog._encode_point(sign_catalog._scalarmult(sign_catalog._BASE_POINT, a))
    prefix = h[32:]
    r = int.from_bytes(hashlib.sha512(prefix + message).digest(), "little") % sign_catalog._L
    r_bytes = sign_catalog._encode_point(sign_catalog._scalarmult(sign_catalog._BASE_POINT, r))
    k = int.from_bytes(hashlib.sha512(r_bytes + pub + message).digest(), "little") % sign_catalog._L
    s = (r + k * a) % sign_catalog._L
    return pub, r_bytes + s.to_bytes(32, "little")


class PayloadHashTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.plugin = Path(self.temp.name)
        (self.plugin / "manifest.json").write_text(
            json.dumps({"files": ["z.qml", "a.qml", "a.qml", "README.md", "LICENSE"]}),
            encoding="utf-8",
        )
        (self.plugin / "z.qml").write_bytes(b"z")
        (self.plugin / "a.qml").write_bytes(b"a")
        (self.plugin / "README.md").write_bytes(b"readme")
        (self.plugin / "LICENSE").write_bytes(b"license")

    def tearDown(self):
        self.temp.cleanup()

    def test_hashes_sorted_unique_paths_with_nul_framing(self):
        expected = hashlib.sha256(
            b"LICENSE\0license\0README.md\0readme\0a.qml\0a\0z.qml\0z\0"
        ).hexdigest()
        self.assertEqual(payload_sha256(self.plugin), expected)

    def test_rejects_parent_path(self):
        manifest = {"files": ["README.md", "LICENSE", "../outside.qml"]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "unsafe manifest path"):
            payload_sha256(self.plugin)

    def test_rejects_windows_parent_path(self):
        manifest = {"files": ["README.md", "LICENSE", r"..\outside.qml"]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "unsafe manifest path"):
            payload_sha256(self.plugin)

    def test_rejects_absolute_path(self):
        manifest = {"files": ["README.md", "LICENSE", "/etc/passwd"]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "unsafe manifest path"):
            payload_sha256(self.plugin)

    def test_rejects_symlink(self):
        target = self.plugin / "target.qml"
        target.write_bytes(b"target")
        (self.plugin / "link.qml").symlink_to(target)
        manifest = {"files": ["README.md", "LICENSE", "link.qml"]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "not a regular file"):
            payload_sha256(self.plugin)

    def test_rejects_symlinked_parent_directory(self):
        target = self.plugin / "target"
        target.mkdir()
        (target / "plugin.qml").write_bytes(b"target")
        (self.plugin / "linked").symlink_to(target, target_is_directory=True)
        manifest = {"files": ["README.md", "LICENSE", "linked/plugin.qml"]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "not a regular file"):
            payload_sha256(self.plugin)

    def test_rejects_non_string_file_list(self):
        manifest = {"files": [3]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "list of relative paths"):
            payload_sha256(self.plugin)

    def test_rejects_noncanonical_path(self):
        manifest = {"files": ["README.md", "LICENSE", "./a.qml"]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "unsafe manifest path"):
            payload_sha256(self.plugin)

    def test_requires_package_documentation(self):
        manifest = {"files": ["a.qml", "z.qml"]}
        (self.plugin / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "README.md and LICENSE"):
            payload_sha256(self.plugin)

    def test_rejects_non_object_manifest(self):
        (self.plugin / "manifest.json").write_text("null", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "JSON object"):
            payload_sha256(self.plugin)


class ValidatePluginsSigningTests(unittest.TestCase):
    """Ensure validate_plugins enforces real Ed25519 verification on manifest['signing']."""

    TEST_SEED = bytes.fromhex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
    KEY_ID = b"\x01\x02\x03\x04\x05\x06\x07\x08"

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.plugin = Path(self.temp.name) / "signed-sample"
        self.plugin.mkdir(parents=True)
        (self.plugin / "Main.qml").write_text(
            "import QtQuick\nItem { Accessible.name: \"Sample\" }\n",
            encoding="utf-8",
        )
        (self.plugin / "README.md").write_text("# Signed Sample\n", encoding="utf-8")
        (self.plugin / "LICENSE").write_text("MIT\n", encoding="utf-8")
        self.manifest = {
            "schemaVersion": 3,
            "id": "signed-sample",
            "name": "Signed Sample",
            "version": "1.0.0",
            "description": "Validates Ed25519 manifest signing.",
            "author": "Test Author",
            "license": "MIT",
            "entrypoint": "Main.qml",
            "files": ["Main.qml", "README.md", "LICENSE"],
            "capabilities": {"processCommands": [], "networkHosts": [], "settings": {}},
        }
        self._write_signed_manifest()

    def tearDown(self):
        self.temp.cleanup()

    def _write_signed_manifest(self) -> tuple[str, str]:
        (self.plugin / "manifest.json").write_text(
            json.dumps(self.manifest, indent=2) + "\n",
            encoding="utf-8",
        )
        digest = payload_sha256(self.plugin).encode("ascii")
        pub32, sig64 = _ed25519_test_keypair_and_sign(self.TEST_SEED, digest)
        pub_b64 = base64.b64encode(b"Ed" + self.KEY_ID + pub32).decode("ascii")
        sig_b64 = base64.b64encode(b"Ed" + self.KEY_ID + sig64).decode("ascii")
        manifest = dict(self.manifest)
        manifest["signing"] = {"publicKey": pub_b64, "signature": sig_b64}
        (self.plugin / "manifest.json").write_text(
            json.dumps(manifest, indent=2) + "\n",
            encoding="utf-8",
        )
        return pub_b64, sig_b64

    def test_valid_ed25519_signature_passes_validate_plugin_dir(self):
        errors, manifest, _ = validate_plugins.validate_plugin_dir(self.plugin)
        self.assertEqual(errors, [])
        self.assertIsNotNone(manifest)

    def test_tampered_payload_file_fails_ed25519_verification(self):
        (self.plugin / "Main.qml").write_text(
            "import QtQuick\nItem { width: 99 }\n",
            encoding="utf-8",
        )
        errors, _, _ = validate_plugins.validate_plugin_dir(self.plugin)
        self.assertTrue(any("bad-signature" in err for err in errors), errors)

    def test_tampered_signature_byte_fails_ed25519_verification(self):
        manifest = json.loads((self.plugin / "manifest.json").read_text(encoding="utf-8"))
        sig_raw = bytearray(base64.b64decode(manifest["signing"]["signature"]))
        sig_raw[-1] ^= 0x01
        manifest["signing"]["signature"] = base64.b64encode(bytes(sig_raw)).decode("ascii")
        (self.plugin / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

        errors, _, _ = validate_plugins.validate_plugin_dir(self.plugin)
        self.assertTrue(any("bad-signature" in err for err in errors), errors)

    def test_mismatched_key_id_and_prehashed_ed_tag_are_rejected(self):
        manifest = json.loads((self.plugin / "manifest.json").read_text(encoding="utf-8"))
        sig_raw = bytearray(base64.b64decode(manifest["signing"]["signature"]))

        wrong_key_sig = bytes(sig_raw[:2]) + (b"\x99" * 8) + bytes(sig_raw[10:])
        manifest["signing"]["signature"] = base64.b64encode(wrong_key_sig).decode("ascii")
        (self.plugin / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        errors, _, _ = validate_plugins.validate_plugin_dir(self.plugin)
        self.assertTrue(any("signing.signature is malformed" in err for err in errors), errors)

        prehashed_sig = b"ED" + bytes(sig_raw[2:])
        manifest["signing"]["signature"] = base64.b64encode(prehashed_sig).decode("ascii")
        (self.plugin / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        errors, _, _ = validate_plugins.validate_plugin_dir(self.plugin)
        self.assertTrue(any("signing.signature is malformed" in err for err in errors), errors)

    @unittest.skipUnless(shutil.which("minisign"), "minisign installed in CI")
    def test_ephemeral_minisign_signed_plugin_passes_validate_plugin_dir(self):
        with tempfile.TemporaryDirectory() as key_dir:
            secret = Path(key_dir) / "author.key"
            public = Path(key_dir) / "author.pub"
            subprocess.run(
                ["minisign", "-G", "-s", str(secret), "-p", str(public), "-W"],
                check=True,
                capture_output=True,
            )
            rc = sign_catalog.main([
                "--plugin", str(self.plugin),
                "--sign",
                "--secret-key", str(secret),
                "--public-key", str(public),
                "--write-manifest",
            ])
            self.assertEqual(rc, 0)
            errors, _, _ = validate_plugins.validate_plugin_dir(self.plugin)
            self.assertEqual(errors, [])


if __name__ == "__main__":
    unittest.main()
