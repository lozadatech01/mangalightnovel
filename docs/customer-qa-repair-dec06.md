# Customer QA repair (December 6, 2026)

Production logs showed Classroom checkout failed, not changed offers. Fix confirmation timestamp mismatch (transaction start vs statement order creation); future confirmation bound to wall clock. Same-page recovery uses current offer and preserves selected quantity and order key.

Database and build tests are not equivalent to authenticated browser acceptance. Require actual fresh purchase/cart/playback evidence.
