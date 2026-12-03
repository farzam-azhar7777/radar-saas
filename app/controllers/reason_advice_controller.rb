class ReasonAdviceController < ApplicationController
  def apply
    suggestion = ReasonAdvice.apply!(params[:key])
    redirect_back fallback_location: root_path, notice: suggestion ? suggestion.done : "That suggestion no longer applies."
  end

  def dismiss
    ReasonAdvice.dismiss!(params[:key])
    redirect_back fallback_location: root_path, notice: "Hidden. Radar won't suggest it again."
  end
end
