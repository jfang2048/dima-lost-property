def case_timeline(db, report_id):
    return [
        dict(row)
        for row in db.execute(
            "SELECT event, occurred_at FROM case_events WHERE report_id = ? ORDER BY id",
            (report_id,),
        )
    ]
