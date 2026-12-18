#!/bin/bash

if [ ! -d ${HOME}/example ]; then
  mkdir -p ${HOME}/example
  cp /opt/jupyter-with-jenkins/resource/*.ipynb ${HOME}/example/
  cp /opt/jupyter-with-jenkins/resource/*.md ${HOME}/example/
  cp -fr /opt/jupyter-with-jenkins/resource/images ${HOME}/example/
  chown ${NB_USER} -R ${HOME}/example
fi
