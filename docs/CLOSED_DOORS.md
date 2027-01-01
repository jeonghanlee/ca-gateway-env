# Closed Doors

Candidates that were examined and left unchanged. Each one was examined by reading
the files, without a run.

| Keep verdict | Premise | Evidence | Date | Examined commit |
| --- | --- | --- | --- | --- |
| The instance files of the role and the example files stay two sets | The role owns the files of its two instances; the examples serve the manual setup. Their rules agree. | `ansible/roles/ca_gateway/templates/instance.*.j2`, `site-template/example/` | 2027-01-01 | dcdcf506fe966a2006c52f82d6be391a17dab2fd |
| The lists of installed files stay in their places | The installer, its check, its removal, and the role each need their own list. The lists agree. | `bin/setup-service.bash`, `ansible/roles/ca_gateway/vars/main.yml` | 2027-01-01 | dcdcf506fe966a2006c52f82d6be391a17dab2fd |
| The rule for instance names stays in two sudo forms | sudo before 1.9.10 has no regular expression arguments. Both forms admit the same names. | `site-template/ca-gateway.sudoers.in`, `site-template/ca-gateway.sudoers-glob.in` | 2027-01-01 | dcdcf506fe966a2006c52f82d6be391a17dab2fd |
| The Channel Access ports stay named in the role and the README | The role writes the rules, its preflight refuses other openings, and the README serves the manual setup. The ports agree. | `ansible/roles/ca_gateway/vars/main.yml`, `ansible/roles/ca_gateway/tasks/preflight.yml`, `README.md` | 2027-01-01 | dcdcf506fe966a2006c52f82d6be391a17dab2fd |
| The role and `make` keep computing the directory name of the system apart | The role decides it before the checkout exists on the host. Both give the same name on the two systems that the role supports. | `ansible/roles/ca_gateway/vars/main.yml`, `configure/CONFIG_VARS` | 2027-01-01 | dcdcf506fe966a2006c52f82d6be391a17dab2fd |
