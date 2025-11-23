
FROM ubuntu:22.04 AS builder
ENV DEBIAN_FRONTEND=noninteractive
ARG SCALA_VERSION=2.12
ARG PYTHON_VERSION=3.11
ARG ICEBERG_VERSION=1.5.0
ARG JAVA_VERSION=17


# --- Базовые пакеты ---
RUN apt-get update && apt-get install -y --no-install-recommends \
    wget curl ca-certificates gnupg2 software-properties-common unzip build-essential git \
    && rm -rf /var/lib/apt/lists/*

# --- Python 3.11 ---
RUN apt-get update && apt-get install -y --no-install-recommends \
    python3.11 python3.11-dev python3.11-venv python3-pip \
    && ln -sf /usr/bin/python3.11 /usr/bin/python3 \
    && ln -sf /usr/bin/python3.11 /usr/bin/python \
    && rm -rf /var/lib/apt/lists/*

# --- Java 17 ---
RUN apt-get update && apt-get install -y --no-install-recommends \
    openjdk-17-jdk \
    && rm -rf /var/lib/apt/lists/*
ENV JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
ENV PATH=${JAVA_HOME}/bin:${PATH}

# --- Spark ---
ARG SPARK_VERSION=3.5.0
ARG HADOOP_VERSION=3
ARG SPARK_ARCHIVE=spark-${SPARK_VERSION}-bin-hadoop${HADOOP_VERSION}.tgz
ARG SPARK_URL=https://archive.apache.org/dist/spark/spark-${SPARK_VERSION}/${SPARK_ARCHIVE}

WORKDIR /opt

RUN echo "Downloading Spark ${SPARK_VERSION} with Hadoop ${HADOOP_VERSION}" && \
    echo "URL: ${SPARK_URL}" && \
    echo "Archive: ${SPARK_ARCHIVE}" && \
    wget --progress=bar:force ${SPARK_URL} -O ${SPARK_ARCHIVE} && \
    echo "Download completed, file size:" && \
    ls -lh ${SPARK_ARCHIVE} && \
    tar -xzf ${SPARK_ARCHIVE} && \
    mv spark-${SPARK_VERSION}-bin-hadoop${HADOOP_VERSION} spark && \
    rm ${SPARK_ARCHIVE} && \
    echo "Spark installed successfully"

ENV SPARK_HOME=/opt/spark
ENV PATH=${SPARK_HOME}/bin:${PATH}
ENV PYTHONPATH=${SPARK_HOME}/python:${SPARK_HOME}/python/lib/py4j-*-src.zip:${PYTHONPATH}


# --- Iceberg + Hadoop AWS + AWS SDK ---
RUN set -x && \
    cd ${SPARK_HOME}/jars/ && \
    wget -q https://repo1.maven.org/maven2/org/apache/iceberg/iceberg-spark-runtime-3.5_2.12/1.4.2/iceberg-spark-runtime-3.5_2.12-1.4.2.jar && \
    wget -q https://repo1.maven.org/maven2/org/apache/iceberg/iceberg-aws/1.4.2/iceberg-aws-1.4.2.jar && \
    wget -q https://repo1.maven.org/maven2/org/apache/hadoop/hadoop-aws/3.3.4/hadoop-aws-3.3.4.jar && \
    wget -q https://repo1.maven.org/maven2/com/amazonaws/aws-java-sdk-bundle/1.12.262/aws-java-sdk-bundle-1.12.262.jar && \
    echo "Downloaded JAR files:" && \
    ls -la iceberg-* hadoop-aws* aws-java-sdk* && \
    echo "✅ All JAR files downloaded successfully"

    # --- Python пакеты ---
RUN python3 -m pip install --no-cache-dir \
    findspark \
    py4j \
    boto3 \
    && \
    echo "✅ All Python packages installed successfully"

RUN apt-get update && apt-get install -y rsync && rm -rf /var/lib/apt/lists/*
RUN apt-get update && apt-get install -y nano && rm -rf /var/lib/apt/lists/*




# --- Spark конфиг ---
RUN mkdir -p ${SPARK_HOME}/conf && \
    echo "spark.sql.extensions=org.apache.iceberg.spark.extensions.IcebergSparkSessionExtensions" > ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.sql.catalog.spark_catalog=org.apache.iceberg.spark.SparkSessionCatalog" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.sql.catalog.spark_catalog.type=hadoop" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.sql.catalog.spark_catalog.warehouse=s3a://warehouse/" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.hadoop.fs.s3a.endpoint=http://minio:9000" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.hadoop.fs.s3a.access.key=minioadmin" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.hadoop.fs.s3a.secret.key=minioadmin" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.hadoop.fs.s3a.path.style.access=true" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.hadoop.fs.s3a.connection.ssl.enabled=false" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.hadoop.fs.s3a.impl=org.apache.hadoop.fs.s3a.S3AFileSystem" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.sql.catalog.local=org.apache.iceberg.spark.SparkCatalog" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.sql.catalog.local.type=hadoop" >> ${SPARK_HOME}/conf/spark-defaults.conf && \
    echo "spark.sql.catalog.local.warehouse=/opt/iceberg-warehouse" >> ${SPARK_HOME}/conf/spark-defaults.conf



WORKDIR /workspace

ENV AWS_REGION=us-east-1
ENV AWS_ACCESS_KEY_ID=minioadmin
ENV AWS_SECRET_ACCESS_KEY=minioadmin

ENTRYPOINT ["/bin/bash"]