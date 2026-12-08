"""Public author links must remain usable without Cloudflare JavaScript."""

import pytest

from preserve_email_links import preserve_email_links


@pytest.mark.parametrize("link", [
    '<a href="mailto:author@example.com">author@example.com</a>',
    '<a class="email" href="mailto:author@example.com">\nAuthor\n</a>',
])
def test_preserve_author_link(link):
    html = f'<p>{link}</p>'
    expected = f'<p><!--email_off-->{link}<!--/email_off--></p>'
    assert preserve_email_links(html) == expected
    assert preserve_email_links(expected) == expected


def test_leave_other_links_unchanged():
    html = '<a href="https://example.com">Example</a><p>No email</p>'
    assert preserve_email_links(html) == html
