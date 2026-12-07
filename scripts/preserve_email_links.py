"""Keep public author mailto links intact behind Cloudflare."""

from pathlib import Path
import re
import sys


def preserve_email_links(html: str) -> str:
    """Exclude author links from Cloudflare's broken email-protection URL."""
    return re.sub(
        r'(?<!<!--email_off-->)(<a\b[^>]*\bhref="mailto:[^"]*"[^>]*>.*?</a>)',
        r'<!--email_off-->\1<!--/email_off-->',
        html,
        flags=re.DOTALL,
    )


if __name__ == "__main__":
    path = Path(sys.argv[1])
    path.write_text(
        preserve_email_links(path.read_text(encoding="utf-8")),
        encoding="utf-8",
    )
