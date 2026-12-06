// Echte Antworten des Backends (aufgezeichnet), damit die Tests das reale JSON-Format prüfen.

enum Fixtures {
    static let login = #"""
{"token":"test-token","user":{"id":"0ebe82b6-d573-48e0-90a4-b16ed87ff39b","email":"christoph@example.com","display_name":"Christoph"}}
"""#

    static let me = #"""
{"id":"0ebe82b6-d573-48e0-90a4-b16ed87ff39b","email":"christoph@example.com","display_name":"Christoph","outlook_connected":false}
"""#

    static let households = #"""
[{"id":"e3a325f1-a287-4428-8186-5ab7712a1ecd","name":"Christoph & Eva","role":"owner"}]
"""#

    static let household = #"""
{"id":"e3a325f1-a287-4428-8186-5ab7712a1ecd","name":"Christoph & Eva","invite_code":"1e780b73ab83","created_at":"2026-12-06T13:27:57.958Z","members":[{"id":"0ebe82b6-d573-48e0-90a4-b16ed87ff39b","display_name":"Christoph","email":"christoph@example.com","role":"owner"}],"topics":[{"id":"5b3a227e-a41b-47fe-bbbf-5270694d8e2e","name":"Sport & Vereine","icon":"figure.run","color":"#34C759","sort_order":0},{"id":"99c5947b-2272-4820-a1f3-f261434e11f8","name":"Urlaub & Reisen","icon":"airplane","color":"#0A84FF","sort_order":1},{"id":"e8065b84-57d1-4ef6-9ded-238a24376757","name":"Ausbildung & Weiterbildung","icon":"graduationcap","color":"#AF52DE","sort_order":2},{"id":"caac7b26-fe75-484a-aaed-ed308d557f15","name":"Haushalt","icon":"house","color":"#FF9F0A","sort_order":3},{"id":"5ae9498c-d7dc-4250-a0d1-88398a7de482","name":"Finanzen","icon":"eurosign.circle","color":"#30B0C7","sort_order":4},{"id":"19b12570-4246-49f9-98ec-0845266d42bb","name":"Gesundheit","icon":"heart","color":"#FF375F","sort_order":5},{"id":"2bd908e3-cffe-4ce5-b65d-39d279f330f0","name":"Social Media","icon":"bubble.left.and.bubble.right","color":"#5E5CE6","sort_order":6}],"circles":[{"id":"82572a2c-2bac-4cdb-b0b8-e5b804bf8858","name":"Ich","icon":"person","sort_order":0},{"id":"61bf275e-f0d6-4686-a03e-8fb41ff6ab08","name":"Paar","icon":"heart.circle","sort_order":1},{"id":"9e76889f-81cd-4205-bd58-49d5f3928d03","name":"Familie","icon":"figure.2.and.child.holdinghands","sort_order":2},{"id":"14ecba15-59e6-4123-a6fc-4d9c77ab94f2","name":"Freunde","icon":"person.3","sort_order":3}]}
"""#

    static let itemCreated = #"""
{"id":"ff00321f-aac6-4afc-a30b-15c818329954","household_id":"e3a325f1-a287-4428-8186-5ab7712a1ecd","created_by":"0ebe82b6-d573-48e0-90a4-b16ed87ff39b","assignee_id":null,"title":"Sommerurlaub planen","notes":"","size":null,"status":"idea","topic_id":null,"circle_id":null,"is_private":false,"due_date":null,"scheduled_start":null,"scheduled_end":null,"checklist":[],"links":[],"sort_order":0,"created_at":"2026-12-06T13:27:58.042Z","updated_at":"2026-12-06T13:27:58.042Z","deleted_at":null}
"""#

    static let itemPatched = #"""
{"id":"ff00321f-aac6-4afc-a30b-15c818329954","household_id":"e3a325f1-a287-4428-8186-5ab7712a1ecd","created_by":"0ebe82b6-d573-48e0-90a4-b16ed87ff39b","assignee_id":null,"title":"Sommerurlaub planen","notes":"","size":"big_rock","status":"idea","topic_id":"99c5947b-2272-4820-a1f3-f261434e11f8","circle_id":null,"is_private":false,"due_date":"2027-03-01","scheduled_start":"2027-01-05T17:00:00.000Z","scheduled_end":"2027-01-05T18:30:00.000Z","checklist":[{"done":false,"text":"Fähre buchen"}],"links":[{"url":"https://example.com","title":"Fähre"}],"sort_order":0,"created_at":"2026-12-06T13:27:58.042Z","updated_at":"2026-12-06T13:27:58.092Z","deleted_at":null}
"""#

    static let items = #"""
{"items":[{"id":"ff00321f-aac6-4afc-a30b-15c818329954","household_id":"e3a325f1-a287-4428-8186-5ab7712a1ecd","created_by":"0ebe82b6-d573-48e0-90a4-b16ed87ff39b","assignee_id":null,"title":"Sommerurlaub planen","notes":"","size":"big_rock","status":"idea","topic_id":"99c5947b-2272-4820-a1f3-f261434e11f8","circle_id":null,"is_private":false,"due_date":"2027-03-01","scheduled_start":"2027-01-05T17:00:00.000Z","scheduled_end":"2027-01-05T18:30:00.000Z","checklist":[{"done":false,"text":"Fähre buchen"}],"links":[{"url":"https://example.com","title":"Fähre"}],"sort_order":0,"created_at":"2026-12-06T13:27:58.042Z","updated_at":"2026-12-06T13:27:58.092Z","deleted_at":null}],"server_time":"2026-12-06T13:27:58.103Z"}
"""#

    static let comments = #"""
[{"id":"f7f55028-a88c-4415-a76d-cfbaf6d00952","body":"Juli?","created_at":"2026-12-06T13:27:58.112Z","author_id":"0ebe82b6-d573-48e0-90a4-b16ed87ff39b","author_name":"Christoph"}]
"""#

    static let glass = #"""
{"from":"2027-01-04T00:00:00Z","to":"2027-01-11T00:00:00Z","total_minutes":10080,"layers":[{"size":"big_rock","scheduled_count":1,"scheduled_minutes":90,"unscheduled_open":0},{"size":"pebble","scheduled_count":0,"scheduled_minutes":0,"unscheduled_open":0},{"size":"sand","scheduled_count":0,"scheduled_minutes":0,"unscheduled_open":0}],"inbox_count":0,"hint":null}
"""#
}
