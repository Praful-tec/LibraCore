#!/usr/bin/env python3
"""Fail CI if Testcontainers did not execute the real MySQL integration suite."""

import sys
import xml.etree.ElementTree as ET
from pathlib import Path

EXPECTED_CLASS = "com.library.MySqlCirculationIntegrationTest"
MIN_EXECUTED_TESTS = 14

if len(sys.argv) != 2:
    raise SystemExit("Usage: verify-mysql-integration.py <surefire-report.xml>")

report = Path(sys.argv[1])
print(f"Surefire report path: {report}")
print(f"Surefire report exists: {report.is_file()}")
if not report.is_file():
    print("Test suite name: <unavailable>")
    print("Total test count: 0")
    print("Executed test count: 0")
    print("Skipped test count: 0")
    print("Failure count: 0")
    print("Error count: 0")
    raise SystemExit(f"Missing MySQL integration test report: {report}")

try:
    root = ET.parse(report).getroot()
except ET.ParseError as exc:
    print("Test suite name: <unavailable>")
    print("Total test count: 0")
    print("Executed test count: 0")
    print("Skipped test count: 0")
    print("Failure count: 0")
    print("Error count: 0")
    raise SystemExit(f"Invalid Surefire XML report: {exc}") from exc

all_suites = [root] if root.tag == "testsuite" else list(root.iter("testsuite"))
suites = [node for node in all_suites if node.attrib.get("name") == EXPECTED_CLASS]
suite_name = ", ".join(node.attrib.get("name", "<unnamed>") for node in suites)
if not suite_name:
    suite_name = ", ".join(node.attrib.get("name", "<unnamed>") for node in all_suites) or "<none>"
cases = [case for suite in suites for case in suite.findall("testcase")]
tests = len(cases)
failures = sum(case.find("failure") is not None for case in cases)
errors = sum(case.find("error") is not None for case in cases)
skipped = sum(case.find("skipped") is not None for case in cases)
executed = tests - skipped
print(f"Test suite name: {suite_name}")
print(f"Total test count: {tests}")
print(f"Executed test count: {executed}")
print(f"Skipped test count: {skipped}")
print(f"Failure count: {failures}")
print(f"Error count: {errors}")
if not suites:
    raise SystemExit(f"Surefire report contains no {EXPECTED_CLASS} suite")
if executed < MIN_EXECUTED_TESTS or failures or errors or skipped:
    raise SystemExit(
        f"{EXPECTED_CLASS} must execute >={MIN_EXECUTED_TESTS} tests with no skips; "
        f"tests={tests}, executed={executed}, failures={failures}, errors={errors}, skipped={skipped}"
    )
print(f"MySQL integration verified: class={EXPECTED_CLASS}, executed={executed}, failures=0, errors=0, skipped=0")
