# Run: ruby ci/fastlane/review_lane_check_test.rb
require "minitest/autorun"
require "tmpdir"
require_relative "review_lane_check"

class ReviewLaneCheckTest < Minitest::Test
  FIX = File.join(__dir__, "review_lane_check_fixtures")
  FLAGS = File.expand_path("../../docs/release/flags.json", __dir__)

  def test_false_passes_even_with_shop_enabled
    assert_empty ReviewLaneCheck.violations(File.join(FIX, "pass.plist"), FLAGS)
  end

  def test_in_review_true_fails
    problems = ReviewLaneCheck.violations(File.join(FIX, "in_review.plist"), FLAGS)
    assert_equal 1, problems.size
    assert_match(/inReview is true/, problems.first)
  end

  def test_listed_flag_on_fails
    problems = ReviewLaneCheck.violations(File.join(FIX, "flag_on.plist"), FLAGS)
    assert_equal 1, problems.size
    assert_match(/assistantVoice/, problems.first)
  end

  def test_missing_flag_list_fails_closed
    assert_raises(RuntimeError) { ReviewLaneCheck.violations(File.join(FIX, "pass.plist"), "/nonexistent/flags.json") }
  end

  def test_on_values
    assert ReviewLaneCheck.on?("TRUE")
    assert ReviewLaneCheck.on?("1")
    assert ReviewLaneCheck.on?('{"isEnabled":true}')
    refute ReviewLaneCheck.on?("false")
    refute ReviewLaneCheck.on?(nil)
    refute ReviewLaneCheck.on?('{"isEnabled":false}')
    refute ReviewLaneCheck.on?("{not json")
  end
end
