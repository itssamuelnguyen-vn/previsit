# `expect { ... }.to not_change(User, :count).and have_enqueued_mail(...)`:
# RSpec cannot chain `.and` after `not_to`, so a negated matcher is needed.
RSpec::Matchers.define_negated_matcher :not_change, :change
