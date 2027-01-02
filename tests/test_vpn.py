import base64
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / ".config/quickshell/modules/settings"))
import vpn


class VPNTests(unittest.TestCase):
    def setUp(self):
        self.key = base64.b64encode(os.urandom(32)).decode()
        self.text = f"""[Interface]
PrivateKey = {self.key}
Address = 10.1.2.3/32
DNS = 10.1.2.1
[Peer]
# Example
PublicKey = {self.key}
Endpoint = example.org:51820
AllowedIPs = 0.0.0.0/0
"""

    def test_preview(self):
        with tempfile.TemporaryDirectory() as folder, patch.dict(os.environ, XDG_RUNTIME_DIR=folder):
            with patch.object(vpn, "run", return_value="global"):
                items = vpn.handle(dict(op="preview", text=self.text * 2))["items"]
            self.assertEqual(len(items), 2)
            self.assertEqual(items[0]["name"], "Example")
            self.assertTrue(items[0]["block"])
            self.assertNotIn(self.key, str(items))
            conn = vpn.prepare(vpn.parse(self.text, True)[1], "Test")
            info = vpn.profile(conn, "")
            self.assertFalse(info["auto"])
            self.assertIn("::/0", info["details"])
            self.assertEqual(os.listdir(folder), [])

    def test_split(self):
        item, config = vpn.parse(self.text.replace("0.0.0.0/0", "10.0.0.0/8"), True)
        self.assertFalse(item["offer"])
        self.assertNotIn("::/0", config)

    def test_invalid(self):
        for invalid in ("PublicKey = invalid", "Endpoint = host:99999", "PostUp = script"):
            with self.assertRaises(vpn.Problem) as error:
                vpn.parse(self.text + invalid)
            self.assertNotIn(self.key, str(error.exception))
