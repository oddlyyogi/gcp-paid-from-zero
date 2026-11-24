# Google Cloud: The Paid Services

Code for four chapters: a production database on Cloud SQL, a global front door, private servers, and Kubernetes with the real bill.

These commands create resources that cost money. Set a budget, note that a budget alert does not stop spending, and delete the project when finished.

- `app/`: the sample shop (Python standard library only)
- `load/load.py`: a load tester that always stops (byte, request and time caps) and only accepts our own hosts
- `bigquery/capped.py`: dry run, per-query cap and total cap
- `chapters/`: the files and commands of each chapter

Test: `python3 tests/test_all.py`
