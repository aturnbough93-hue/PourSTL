#!/usr/bin/env python3
"""Check that the QA failure summary names the failing tests."""

import unittest

import print_qa_failures as failures


class PrintQAFailuresTests(unittest.TestCase):
    def test_names_each_failed_case_once(self):
        log = "\n".join([
            "Test Case '-[QAPassTests testWhatCanIMakeListsAStockedDrink]' failed (1.2 seconds).",
            "Test Case '-[QAPassTests testSearchFiltersTheLocalLibrary]' passed (0.4 seconds).",
            "Test Case '-[QAPassTests testWhatCanIMakeListsAStockedDrink]' failed (1.2 seconds).",
            "/tmp/QAPassTests.swift:242: error: -[QAPassTests testWhatCanIMakeListsAStockedDrink] : XCTAssertTrue failed",
        ])
        summary = failures.summarize(log)
        self.assertIn("QAPassTests.testWhatCanIMakeListsAStockedDrink", summary)
        self.assertEqual(summary.count("QAPassTests.testWhatCanIMakeListsAStockedDrink"), 1)
        self.assertNotIn("testSearchFiltersTheLocalLibrary", summary)
        self.assertIn("XCTAssertTrue failed", summary)

    def test_says_when_the_log_has_no_failed_case(self):
        summary = failures.summarize("Build succeeded\n")
        self.assertIn("No failed XCTest case names were found", summary)


if __name__ == "__main__":
    unittest.main()
