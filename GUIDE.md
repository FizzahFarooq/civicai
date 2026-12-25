# DevOps Assignment 4: step-by-step guide

Replace words in CAPITALS (MASTER_PRIVATE_IP ...) with your own values.
**Take the screenshot at each 📸. They are needed for the report.**
Stop both instances whenever you take a break.

## Step 1. Prepare the CivicAI folder (on your laptop, costs nothing)

Use `Desktop\CivicAI` only. In PowerShell:
```powershell
cd $HOME\Desktop\CivicAI
git status
git pull
```
Unzip `a4-kit.zip`. Copy everything INSIDE the `a4-kit` folder into `Desktop\CivicAI`, choose "Replace".
```powershell
git add .
git status        # .env must NOT be in this list
git commit -m "Assignment 4: RESPONSE_DELAY, Kubernetes, monitoring, pipeline"
git push
```
What changed in the app: `/` now waits RESPONSE_DELAY seconds, and `/healthz` answers at once.
Kubernetes checks `/healthz`, so a delayed home page does not get your pods marked "not ready".

## Step 2. AWS machines

1. Create one security group `a4-sg`. Inbound rules:

| Port | Source | Why |
|---|---|---|
| 22 | My IP | SSH |
| 30080 | 0.0.0.0/0 | web app |
| 9090 | 0.0.0.0/0 | Prometheus |
| 3000 | 0.0.0.0/0 | Grafana |
| 8080 | 0.0.0.0/0 | Jenkins (GitHub webhook) |
| All traffic | a4-sg itself | master and worker talk to each other |

   Add the last rule after the group exists. Do NOT open 30306 (database), 9093, 9100 or 9115 to the internet.
2. Launch both with Ubuntu 24.04, in the SAME subnet, with `a4-sg`:
   - `master`: t3.large, or m7i-flex.large if t3.large is not allowed. 30 GB gp3 disk.
   - `worker`: t3.small. 15 GB gp3 disk.
3. Allocate an Elastic IP and associate it with `master`.
4. Note down: master public IP, MASTER_PRIVATE_IP, WORKER_PRIVATE_IP.

## Step 3. K3s cluster

Master:
```bash
curl -sfL https://get.k3s.io | sh -
sudo cat /var/lib/rancher/k3s/server/node-token
mkdir -p ~/.kube && sudo cp /etc/rancher/k3s/k3s.yaml ~/.kube/config && sudo chown $USER ~/.kube/config
echo 'export KUBECONFIG=~/.kube/config' >> ~/.bashrc && source ~/.bashrc
```
Worker:
```bash
curl -sfL https://get.k3s.io | K3S_URL=https://MASTER_PRIVATE_IP:6443 K3S_TOKEN=PASTE_TOKEN sh -
```
Master: `kubectl get nodes -o wide` must show 2 nodes Ready. 📸

## Step 4. Docker on BOTH machines + first image

```bash
sudo apt update && sudo apt install -y docker.io git
sudo usermod -aG docker $USER      # then log out and back in
```
Master:
```bash
git clone https://github.com/FizzahFarooq/civicai.git && cd civicai
docker login
docker build -t fizzahfarooq/civicai:a4 .
docker push fizzahfarooq/civicai:a4
```

## Step 5. Deploy

Choose new passwords here. The old ones in docker-compose.yml are public on GitHub.
```bash
kubectl create secret generic civicai-secret \
  --from-literal=root-password='CHOOSE_1' \
  --from-literal=db-password='CHOOSE_2' \
  --from-literal=admin-password='CHOOSE_3'
kubectl apply -f k8s/
kubectl get pods,svc,pvc,hpa -o wide      # 📸
```
- Open `http://MASTER_PUBLIC_IP:30080` and submit a report. 📸
- Optional demo data: `kubectl exec deploy/web -- node server/seed.js`
- `web` may restart a few times until MySQL is ready. That is normal.
- Prove persistence: `kubectl delete pod -l app=db`, wait, refresh. The data must still be there. 📸
- `kubectl get hpa` should show a percentage after about a minute, not `<unknown>`.

## Step 6. Monitoring

Node Exporter, on BOTH machines:
```bash
docker run -d --name node-exporter --restart unless-stopped --net=host --pid=host \
  -v /:/host:ro,rslave prom/node-exporter --path.rootfs=/host
```
Gmail: turn on 2-Step Verification for the sender account, then create an App Password at
https://myaccount.google.com/apppasswords

Master, from your cloned repo folder:
```bash
sudo mkdir -p /opt/monitoring && sudo chown $USER /opt/monitoring
cp -r monitoring/* /opt/monitoring/ && cd /opt/monitoring && chmod +x *.sh
sed -i 's/MASTER_PRIVATE_IP/REAL_IP/; s/WORKER_PRIVATE_IP/REAL_IP/' prometheus/prometheus.yml
sed -i 's/SENDER_GMAIL/YOUR_GMAIL/' alertmanager/alertmanager.yml.tmpl
printf '%s' 'YOUR16CHARAPPPASSWORD' > alertmanager/gmail_app_password     # no spaces
sudo chown 65534 alertmanager/gmail_app_password && sudo chmod 400 alertmanager/gmail_app_password
sed 's|__ALERT_TO__|YOUR_OWN_EMAIL|' alertmanager/alertmanager.yml.tmpl > alertmanager/alertmanager.yml
./run-monitoring.sh
docker ps
```
Check:
- `http://MASTER_PUBLIC_IP:9090/targets`: 4 targets, all UP. 📸
- `http://MASTER_PUBLIC_IP:9090/alerts`: 4 rules. 📸
- Prometheus menu Status > Alertmanager discovery: your Alertmanager is listed.
- Email test: on the worker, `docker stop node-exporter`. NodeDown email arrives in about 2 minutes. 📸
  Then `docker start node-exporter`, and the resolved email arrives. 📸

## Step 7. Grafana

1. Open port 3000, log in with admin/admin and set a strong password.
2. Connections > Data sources > Prometheus, URL `http://MASTER_PRIVATE_IP:9090`. Not localhost: Grafana is in a container.
3. New dashboard titled `YOUR_REG_NO Cluster Monitoring`, with these panels:

| Panel | PromQL | Unit / type |
|---|---|---|
| CPU usage | `100 * (1 - avg by (machine) (rate(node_cpu_seconds_total{mode="idle"}[1m])))` | Percent (0-100) |
| Memory usage | `100 * (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)` | Percent (0-100) |
| Disk usage | `100 * (1 - node_filesystem_avail_bytes{mountpoint="/"} / node_filesystem_size_bytes{mountpoint="/"})` | Percent (0-100) |
| Network traffic (query A) | `sum by (machine) (rate(node_network_receive_bytes_total{device!="lo"}[1m]))` | bytes/sec |
| Network traffic (query B) | `sum by (machine) (rate(node_network_transmit_bytes_total{device!="lo"}[1m]))` | bytes/sec |
| Database status | `probe_success{job="blackbox-tcp"}` | Stat, value mapping 1=UP, 0=DOWN |
| Page response time | `probe_duration_seconds{job="blackbox-http"}` | seconds |

4. Save. 📸
5. Administration > Users: create a user with the **Viewer** role. Its password goes in sir's form, so use one you use nowhere else.

## Step 8. HPA load test

```bash
kubectl run load --image=busybox:1.36 --restart=Never -- /bin/sh -c "while true; do wget -q -O- http://web >/dev/null; done"
kubectl get hpa -w                 # second terminal
kubectl get pods -o wide
```
If it does not scale, start more: `load2`, `load3`.
When replicas go above 1: 📸 hpa, 📸 pods, 📸 Grafana.
Then `kubectl delete pod load` (and load2, load3). Scaling down takes 5 minutes or more. 📸
HighCPUUsage or HighPageResponseTime emails during this test are normal.

## Step 9. Jenkins pipeline

Install on the master:
```bash
sudo apt install -y fontconfig openjdk-21-jre
sudo wget -O /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" | sudo tee /etc/apt/sources.list.d/jenkins.list
sudo apt update && sudo apt install -y jenkins

sudo usermod -aG docker jenkins
sudo mkdir -p /var/lib/jenkins/.kube
sudo cp /etc/rancher/k3s/k3s.yaml /var/lib/jenkins/.kube/config
sudo chown -R jenkins:jenkins /var/lib/jenkins/.kube && sudo chmod 600 /var/lib/jenkins/.kube/config
sudo chown jenkins /opt/monitoring/alertmanager /opt/monitoring/alertmanager/alertmanager.yml*
sudo systemctl restart jenkins
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```
In Jenkins (`http://MASTER_PUBLIC_IP:8080`):
1. Install the suggested plugins, plus the **GitHub** plugin if it is missing. Use a strong admin password.
2. Credentials: add Username/Password with ID `dockerhub` (use a Docker Hub access token as the password).
3. Manage Jenkins > System > Global properties > Environment variables. Add ONLY these two for now:
   - `MY_EMAIL` = the email shown by `git log -1 --pretty=%ae`, which must also be the inbox you read
   - `MY_GITHUB` = your GitHub username
4. The new `Jenkinsfile` is already in your repo from Step 1.
5. New Item > Pipeline > "Pipeline script from SCM" > your repo, branch `*/main`. Tick "GitHub hook trigger for GITScm polling".
6. Click **Build Now** once. The webhook only works after a first successful build.
7. GitHub repo > Settings > Webhooks: delete the old Assignment 3 webhook, then add URL `http://MASTER_PUBLIC_IP:8080/github-webhook/` (keep the last slash), type application/json. It must show a green tick.

From now on do not run `kubectl apply -f k8s/02-web.yaml` again: it would put the first image back.

## Step 10. Rehearse sir's test

1. Set `RESPONSE_DELAY` to `4`, commit, push, and note the time.
2. Jenkins starts by itself. 📸 The response time panel jumps to about 4 s. 📸
3. The HighPageResponseTime email reaches YOU. 📸 Total time must be under 10 minutes.
4. Set it back to `0`, push, and wait for the resolved email. 📸
5. Do the whole thing twice.

## Step 11. Before submitting

1. `RESPONSE_DELAY` is `0` and `/alerts` shows nothing firing.
2. Add sir as a GitHub collaborator. He must accept the invitation, and it expires after 7 days. No branch protection on main.
3. Jenkins > Global properties: add a third variable, `EVALUATOR_EMAIL` = sir's address from the assignment.
4. Set the live receiver, which is what the assignment asks for:
   `sudo -u jenkins /opt/monitoring/set-receiver.sh SIRS_ADDRESS`
   From here, any alert goes to him, so stop experimenting. If you push again, repeat this command afterwards.
5. Open all three URLs from your phone on mobile data.
6. Fill in sir's Google form and check your row in the response sheet.
7. Report: Dockerfile, all YAML, docker commands, the 3 config files (App Password masked), Jenkinsfile, PromQL queries, screenshots.

After marks are given: terminate both instances AND release the Elastic IP.

## If something breaks

| Problem | Look at |
|---|---|
| Worker does not join | "All traffic from a4-sg" rule; private IP used in K3S_URL |
| Pod not running | `kubectl describe pod NAME`, `kubectl logs NAME` |
| Target DOWN | private IPs in prometheus.yml; `docker logs prometheus` |
| No email | `docker logs alertmanager`; App Password without spaces |
| Webhook red | port 8080 open; trailing slash in URL |
| Jenkins "permission denied" on docker | restart Jenkins after the usermod command |
