FROM python:3.13-alpine
WORKDIR /app
COPY proxy.py .
USER 65532:65532
EXPOSE 3128
HEALTHCHECK --interval=30s --timeout=5s CMD python -c "import socket; socket.create_connection(('127.0.0.1',3128),2).close()"
CMD ["python", "-u", "proxy.py"]
