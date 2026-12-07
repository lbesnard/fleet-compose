FROM python:3.12-alpine

RUN apk add --no-cache git
# Install mpd-dynamic from our fork (ListenBrainz feed instead of the LastFM one,
# which now needs a LastFM Pro subscription). Dependencies come from its pyproject.toml.
# Bump MPD_DYNAMIC_REF to a commit/tag to pin a version and bust the build cache.
ARG MPD_DYNAMIC_REF=main
RUN pip install --no-cache-dir \
  "git+https://github.com/lbesnard/mpd-dynamic.git@${MPD_DYNAMIC_REF}"

# Work directory
WORKDIR /app

# Run the packaged CLI "mpd-dynamic"
CMD ["mpd-dynamic"]

