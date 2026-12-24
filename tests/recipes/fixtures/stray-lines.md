Prose may say `export BASE=http://localhost:9090/shop;` and `${BASE:-http://localhost:8080}/peekaboot/api`.
Prose with a bare $BASE/peekaboot/api. # bad

```bash
curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api"
curl -s ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api"
curl -sSfL --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api"
curl -s "${BASE:-http://localhost:8080}$REQUEST"
echo "BASE=${BASE:-http://localhost:8080 (the default)}"
BASE=x # bad
  BASE=${BASE:-http://localhost:8080} # bad
export BASE=x; true # bad
true;BASE=x # bad
curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "$BASE/peekaboot/api" # bad
curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE}/peekaboot/api" # bad
curl -fsS --location --max-redirs 0 ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "http://localhost:8080/peekaboot/api" # bad
  "http://localhost:8080/peekaboot/api" # bad
curl -fsS --location --max-redirs 0 "${BASE:-http://localhost:8080}/peekaboot/api" # bad
curl -fsS ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api" # bad
peekaboot_curl "/peekaboot/api" # bad
	BASE=x # bad
curl -sSf ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api" # bad
curl -s -f ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api" # bad
curl -s --fail ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api" # bad
curl -sL ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api" # bad
curl -s --location ${PEEKABOOT_PASSWORD:+-u} ${PEEKABOOT_PASSWORD:+"$PEEKABOOT_USER:$PEEKABOOT_PASSWORD"} "${BASE:-http://localhost:8080}/peekaboot/api" # bad
```

```text
BASE=x
```
