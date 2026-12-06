# CampusConnect 2.0 – Regression Tests

## CC-PIN-001: Pinned Posts

**Test date:** 2026-11-22  
**Platform:** macOS  
**Test account:** Student account  
**Result:** PASSED  
**Test type:** Manual regression test

### Objective

Verify that users can pin up to three posts to their profile, unpin posts, replace pinned posts, and retain their pinned state after logging out and logging back in.

### Test Steps and Results

| Step | Expected Result | Actual Result |
|---|---|---|
| Log in with student account | Profile accessible | Passed |
| Verify initial state | No posts pinned | Passed |
| Pin three posts | All three posts pinned | Passed |
| Attempt to pin a fourth post | Operation rejected with message | Passed |
| Unpin an existing post | Post no longer pinned | Passed |
| Pin another post | New post successfully pinned | Passed |
| Log out and log back in | Pinned posts remain pinned | Passed |

### Observations

- The application correctly enforces a limit of three pinned posts.
- The application displays a Snackbar when the limit is exceeded.
- Users can remove existing pins and replace them with other posts.
- Pinned state persists across authentication sessions.
- No unexpected behavior was observed during the documented test.

### Follow-up Tests

- [ ] CC-PIN-002: Verify visibility from another user account.
- [ ] CC-PIN-003: Verify unauthorized users cannot modify another user's pinned posts.
- [ ] CC-PIN-004: Verify pinned post handling when a pinned post is deleted.

### Conclusion

CC-PIN-001 passed all executed test steps. The existing pinned-post functionality can serve as a regression baseline for the upcoming architectural refactoring.

Note: These manual UI tests do not replace automated tests or verification of Firebase Security Rules.