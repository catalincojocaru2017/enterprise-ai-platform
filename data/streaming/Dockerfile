# Launcher image: it builds the job graph and starts the job. Workers use the standard Beam image of the same version.
FROM gcr.io/dataflow-templates-base/python313-template-launcher-base:flex_templates_base_image_release_20261217_RC00
WORKDIR /template
COPY requirements.txt ticket_events.py ./
RUN pip install --no-cache-dir -r requirements.txt
ENV FLEX_TEMPLATE_PYTHON_PY_FILE=/template/ticket_events.py
