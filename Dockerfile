# Kontejner s webovou verzí Brewly pro školní Kubernetes.
# Brewly nemá vlastní server ani databázi (data jsou ve Firebase), takže
# v kontejneru je jen webový server nginx a hotový web z `flutter build web`.
# Web sestaví GitHub Actions (.github/workflows/docker.yml) ještě před
# sestavením kontejneru.
FROM nginx:stable-alpine

# Nastavení serveru: adresy jako /?stul=4&kod=… vedou na aplikaci,
# soubory aplikace se pokaždé ověří (vždy nejnovější verze).
COPY docker/nginx.conf /etc/nginx/conf.d/default.conf

# Hotový web.
COPY build/web /usr/share/nginx/html

EXPOSE 80
