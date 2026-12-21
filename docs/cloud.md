# Playing without a PC: RuneLite on a cloud server

This guide runs RuneLite on a small rented server instead of a PC at home. You play from
your phone, in Safari or the [iOS app](../ios/README.md), wherever you are. Nothing at
home needs to stay on.

It is for **one player, on their own server**. To host friends, or to use your own domain
name, see [deploy/README.md](../deploy/README.md) instead.

```
 iPhone (Safari or iOS app)          Cloud server (Ubuntu + Docker)
 ┌───────────────────────┐  private  ┌───────────────────────────────┐
 │ Tailscale app          │ ════════► │ Tailscale  → 127.0.0.1:8080   │
 │ https://rl.<tailnet>…  │  HTTPS    │ RuneLite Web → official RuneLite │
 └───────────────────────┘           └───────────────────────────────┘
```

[Tailscale](https://tailscale.com) connects your phone and the server privately. The game
page is never on the public internet: there is no port to open, no domain to buy, and
HTTPS certificates are automatic. Tailscale's personal plan is free.

Expect about 30–45 minutes the first time.

## Before you start: the trade-off

- **Data-centre IP address.** Your account will connect to OSRS from a cloud provider's
  network instead of a home connection. That's allowed, but Jagex treats data-centre
  traffic with more suspicion than home connections, so it carries more risk than
  streaming from your own PC. Only play your own account on the server, and never run
  anything automated.
- **Whoever controls the server can reach your logged-in game.** That's you, and the
  cloud provider. Keep the server's login (SSH key) safe and use a strong password for
  your provider account, with two-factor authentication.
- **It costs a few euros a month** unless the free option below works for you.

## 1. Rent a server

RuneLite needs about **1–2 CPU cores and 2 GB of memory**. A 2-core, 4 GB server is
comfortable for one player. ARM servers work: the image installs RuneLite's ARM build.

| Option | Cost (check current prices) | Notes |
|---|---|---|
| **Hetzner Cloud CAX11** (ARM, 2 vCPU / 4 GB) | About €6 a month, billed by the hour | Recommended in Europe. ARM servers are only in Germany and Finland. In the US or Singapore, pick an x86 plan with 2–3 vCPUs and 4 GB instead (it costs more and includes less traffic) |
| **Oracle Cloud Always Free** (Ampere A1, ARM) | Free | Up to 2 OCPU / 12 GB. Free capacity is often "out of stock" in popular regions, and Oracle can reclaim Always Free instances it considers idle. Needs a card to sign up |
| Any other VPS with 2 cores / 4 GB | Varies | Anything running Ubuntu 24.04 with Docker works |

**Pick a location near you.** Choose the server region closest to where you play from:
every tap travels phone → server → phone. Then pick OSRS worlds near the server, as you
would at home.

When you create the server:
- **Image:** Ubuntu 24.04.
- **SSH key:** add your public key. On a Mac or PC, `ssh-keygen -t ed25519` creates one;
  paste the contents of `~/.ssh/id_ed25519.pub`. Don't use password login.
- **Firewall:** allow only **SSH (TCP 22)** inbound. On Hetzner, create a Cloud Firewall
  with that one rule and attach it. On Oracle, the default security list already allows
  only SSH.

Note the server's public IP address and log in:

```sh
ssh root@<server-ip>          # Oracle's Ubuntu image: ssh ubuntu@<server-ip>
```

## 2. Prepare the server

```sh
# Security updates first.
sudo apt-get update && sudo apt-get -y upgrade

# Docker, using Docker's official install script.
curl -fsSL https://get.docker.com | sudo sh

# 2 GB of swap, so a memory spike slows RuneLite down instead of killing it.
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile
sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

Ubuntu installs security updates automatically from now on.

## 3. Install Tailscale on the server and your phone

On the server:

```sh
curl -fsSL https://tailscale.com/install.sh | sudo sh
sudo tailscale up --hostname rl
```

It prints a login link. Open it on any device and sign in (Google, Apple, Microsoft or
GitHub). The server joins your private network as `rl`.

On your iPhone, install **Tailscale** from the App Store, sign in with the same account,
and turn it on.

## 4. Start RuneLite Web

On the server:

```sh
git clone https://github.com/rairair1/Web-based-rl.git && cd Web-based-rl
cat > .env <<EOF
RLWEB_PASSWORD=$(openssl rand -base64 18)
RLWEB_LISTEN=127.0.0.1:8080
RLWEB_SECURE_COOKIE=1
EOF
cat .env                                  # note the password
sudo docker compose up -d --build
```

The first build takes a few minutes. `RLWEB_LISTEN=127.0.0.1:8080` matters: it keeps
the page off the server's public address. Docker's port publishing ignores Ubuntu's own
firewall, so without it the page could be reachable from the internet if the provider
firewall were ever opened.

Then publish it to your Tailscale network over HTTPS:

```sh
sudo tailscale serve --bg 8080
```

The first time, this asks you to turn on HTTPS for your Tailscale network and prints a
link to do so. Afterwards it shows the address, something like
`https://rl.tail1234.ts.net`. Only your own devices that are signed in to Tailscale can
open it.

## 5. Play

On your phone, with Tailscale on:

- **Safari:** open `https://rl.<your-tailnet>.ts.net`, sign in with the password from
  `.env`, then **Share → Add to Home Screen**.
- **iOS app:** tap **+** and enter `rl.<your-tailnet>.ts.net`.

Then log in to OSRS as described in the main README's
[Logging in to the game](../README.md#logging-in-to-the-game) section. Legacy accounts
log in on RuneLite's login screen. A Jagex Account needs `credentials.properties`, made
once on a Windows or Mac PC; you can borrow one for those few minutes.

Also apply the main README's
[recommended RuneLite settings for phones](../README.md#recommended-runelite-settings-for-phones).
Keep the **GPU plugin off**: cloud servers like these have no GPU.

## Looking after it

| Task | How (in `~/Web-based-rl` on the server) |
|---|---|
| Update RuneLite | It updates itself on every restart: ⚙ Settings → **Restart RuneLite** |
| Update this project and the launcher | `git pull && sudo docker compose build --pull && sudo docker compose up -d` |
| See memory and CPU use | `sudo docker stats` |
| See logs | `sudo docker compose logs --tail 100` |
| Change the web password | Edit `RLWEB_PASSWORD` in `.env`, then `sudo docker compose up -d` |
| Pause costs | Hetzner bills stopped servers too. To stop paying, **delete** the server; your RuneLite settings can be synced with a RuneLite account, or copied first with `sudo docker run --rm -v web-based-rl_rlweb-data:/data -v $PWD:/out ubuntu tar czf /out/rlweb-data.tgz /data` |

Optional extra hardening: run `sudo tailscale set --ssh`, check that `ssh root@rl` works
over Tailscale, then remove the SSH rule from the provider firewall. The server then has
no open ports at all.

## Troubleshooting

- **The page doesn't load on the phone.** Check that Tailscale is on in the iPhone app,
  and that `sudo tailscale serve status` on the server shows the address.
- **"Can't reach" right after starting.** The first build or a RuneLite restart takes a
  minute. Check `sudo docker compose ps` and the logs.
- **RuneLite is slow or freezes.** Run `sudo docker stats`. If memory is near the limit,
  pick a bigger plan or close heavy plugins. Make sure the GPU plugin is off.
- **Laggy taps.** Move the server to a region closer to you, and lower **Image quality**
  in ⚙ Settings on a weak mobile connection.
