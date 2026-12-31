# Authelia on beefunk

Authelia puts one login page in front of the beefunk web apps. Traefik asks it about every request to a
protected app. If you are not logged in, you are sent to `https://authelia.funkybeefunk.duckdns.org` and then
back to the app. One login covers every protected app.

| what | where (in `machines/beefunk/docker-compose/`) |
|------|-------|
| users and their groups | `authelia/users.yml`, committed only as `users.yml.vault` |
| who can open what | `authelia/configuration.yml` |
| which apps are protected | the `middlewares=authelia@docker` labels in `docker-compose.yml` |
| the two secrets | `.env`, committed only as `.env.vault` |
| database, one-time codes | `$DOCKER_CONFIG_PATH/authelia` on the server |

There is no admin page: users and rules live in these files. An app's own login, if it has one, still applies after Authelia.

## First setup

Do steps 1 to 4 **before merging the PR that adds Authelia**: `./fleet decrypt` and `./fleet encrypt` fail while
`users.yml.vault` is missing, and the protected apps are unreachable through traefik until Authelia runs.

**1. On the PR's branch, get a password hash for each user** (it prompts for the password):

```sh
docker run --rm -it authelia/authelia:4.39 authelia crypto hash generate argon2
```

**2. Create `machines/beefunk/docker-compose/authelia/users.yml`**, with the text after `Digest: ` as password:

```yaml
users:
  exampleadmin:
    displayname: "Example Admin"
    password: '$argon2id$v=19$m=65536,t=3,p=4$...'
    email: exampleadmin@example.com   # required, but nothing is sent to it
    groups: [admins]                  # opens every protected app
  exampleuser:
    displayname: "Example User"
    password: '$argon2id$v=19$m=65536,t=3,p=4$...'
    email: exampleuser@example.com
    groups: []                        # opens only the apps that are for everyone
```

**3. Add the two secrets to beefunk's `.env`** (run `./fleet decrypt beefunk` on `main` first if it is not up to date):

```sh
cd machines/beefunk/docker-compose
tail -c1 .env | read -r _ || echo >> .env       # end the last line if needed
echo "AUTHELIA_SESSION_SECRET=$(openssl rand -hex 48)" >> .env
echo "AUTHELIA_STORAGE_KEY=$(openssl rand -hex 48)" >> .env
```

**4. Encrypt and push**, from the root of the repo:

```sh
./fleet encrypt beefunk
git add machines/beefunk/docker-compose/.env.vault machines/beefunk/docker-compose/authelia/users.yml.vault
git status        # users.yml and .env must not be listed
git commit -m "beefunk: authelia users and secrets" && git push
```

**5. Merge, then on beefunk:**

```sh
git pull && ./fleet decrypt beefunk
cd machines/beefunk/docker-compose
mkdir -p "$(grep '^DOCKER_CONFIG_PATH=' .env | cut -d= -f2- | tr -d "\"'")/authelia"   # as the PUID_USER user, not root
docker compose up -d
docker compose logs authelia
```

## Day to day

- **Add a user, change a password or a group**: edit `users.yml`, then `./fleet encrypt beefunk` and commit. Authelia sees the change without a restart.
- **Open an app to everyone**: add its name next to `filebrowserquantum` in `configuration.yml`, then `docker compose restart authelia`.
- **Protect another app**: add the label `traefik.http.routers.<app>.middlewares=authelia@docker`. Without a rule it is for admins only.
- **Stop protecting an app**: remove that label, then `docker compose up -d`.

## Turning on 2FA later (Aegis)

1. In `configuration.yml`, change the `admins` rule from `one_factor` to `two_factor`, then `docker compose restart authelia`.
2. Open a protected app. After the password, choose **Register device**, then **Add**.
3. Authelia asks for a one-time code. There is no email, so read it on beefunk in `$DOCKER_CONFIG_PATH/authelia/notification.txt`.
4. Scan the QR code with Aegis and type the 6 digits it shows. Aegis works offline, but both clocks must be right.

Lost phone: `docker compose exec authelia authelia storage user totp delete <user>`, then register again.
Keep `AUTHELIA_STORAGE_KEY`: without it the registered devices cannot be read any more.

## Not behind Authelia

| apps | why |
|------|-----|
| jellyfin, navidrome, audiobookshelf, komga, romm, piwigo, transmission, aerofoil | used by phone, TV, reader or console apps, which cannot show the login page |
| immich, lingodiary, sonarr, radarr, jackett, transmission-brownfunk | run on evryfunk or brownfunk; only forwarded by beefunk |
| privatebin, picoshare, copyparty | made for sharing links with people who have no account |
| immich-kiosk | runs on unattended screens |
| mympd | the music player may load radio streams from it by its `.local` name |
| flaresolverr, flaresolverr-fr | no web page, only called by other apps |
| grafana | its compose file is encrypted, so its label has to be added by hand |
| memos | not routed by traefik |
| dashy (`home`) | open to everyone, but its config editor and its proxy (`/cors-proxy`, used by the Glances widgets) need an admin login |

calibre-web and cwa are protected, except `/opds` and `/kobo` (e-readers), which they check themselves.

## Limits

- Protected apps only open with their `funkybeefunk.duckdns.org` name, not `.lan`, `.home` or `.local`.
- Only traffic through beefunk's traefik is checked. Ports published with `ports:` skip Authelia: phpmyadmin 3002, amule 4711.
- Calls from other machines to a protected app's API are blocked. If something needs Prowlarr's, put this rule **first**; Prowlarr's API key then protects those paths:

  ```yaml
    - domain: prowlarr.funkybeefunk.duckdns.org
      resources: ['^/api(/|\?|$)', '^/\d+/(api|download)(/|\?|$)']
      policy: bypass
  ```

- While Authelia is down, the protected apps are unreachable through traefik, Portainer included. Use SSH.
