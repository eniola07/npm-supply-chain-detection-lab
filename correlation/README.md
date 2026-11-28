# Group lab alerts into one incident

`npm-lab-incident.json` is one n8n workflow. Every 5 minutes it reads the security alerts index for the last 30 minutes, keeps `npm-lab-dev-1`, `npm-lab-dev-2`, and `npm-lab-ci-runner`, and emits one item per package name or destination IP. A package name is taken from `process.args` when it contains an `@lab/` name. Otherwise the group key is `destination.ip`. This is a grouping demo. It does not score an incident, and it has not been run against the M1 alerts.

## Import

1. In n8n, choose Import from file and select `correlation/npm-lab-incident.json`.
2. Open **Poll alert index**. Replace `https://YOUR-DEPLOYMENT.es.example:443` with the Elasticsearch endpoint for the deployment. Leave the path `/.alerts-security.alerts-default/_search`.
3. Add Header Auth on that node. The header value is the Elastic API key. Create that credential in n8n. Do not paste it into this file, and do not commit `.env`.
4. Save and activate.

The last node is the incident. Add a notification node after it if you want one. A webhook can replace the schedule: add a Webhook node, disconnect **Every 5 minutes**, and connect the webhook to **Group into incidents** if the body is already a list of alert documents or an Elasticsearch search response.
