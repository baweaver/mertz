# typed: strict
# frozen_string_literal: true

require "digest"

module Mertz
  module Arranging
    module Piano
      # A checksum at the end of a plan that Mertz drafted itself. While it fits, nobody changed the plan, and Mertz may
      # make another decision. A plan that somebody edited stays as it is.
      module Seal
        extend T::Sig

        LINE = "# Mertz drafted this. It follows the plan once you change anything in it. Checksum "
        PLACE = T.let(/^#{Regexp.escape(LINE)}(\h+)\s*\z/, Regexp)

        # Characters of the checksum. It only has to tell an edit, and not to keep anybody out.
        LENGTH = 12

        T::Sig::WithoutRuntime.sig { params(plan: String).returns(String) }
        def self.on(plan) = "#{plan.chomp}\n#{LINE}#{checksum(plan)}\n"

        # Whether nothing in a plan has changed since it was sealed. One without a seal can't say.
        T::Sig::WithoutRuntime.sig { params(plan: String).returns(T::Boolean) }
        def self.whole?(plan)
          seal = plan[PLACE, 1]
          !seal.nil? && seal == checksum(plan.sub(PLACE, ""))
        end

        # Line ends and empty lines don't count, since a program may change those.
        T::Sig::WithoutRuntime.sig { params(plan: String).returns(String) }
        def self.checksum(plan)
          lines = plan.lines.map(&:rstrip).reject(&:empty?)
          Digest::SHA256.hexdigest(lines.join("\n")).slice(0, LENGTH).to_s
        end
      end
    end
  end
end
